# What this phone can actually do

Everything below was measured on the target device, a **Nokia G22**: Unisoc T606,
two Cortex-A75 and six Cortex-A55 cores, all capped at 1.61 GHz, 3.8 GB RAM, no
accelerator worth the name. Android 14, `arm64-v8a`.

Reproduce any of it with the benchmark that ships in the app:

```
adb shell am start -n com.julianwohlleber.acimreader/.BenchmarkActivity --es kind supertonic
adb logcat -s ACIMBench:I
```

The sentences are a ladder taken from the book itself, at the word counts that
matter: the corpus has 18,495 sentences averaging 15.5 words, 10th percentile 7,
median 15, 90th percentile 25.

## 1. Kokoro-82M int8 cannot stream here

This is the model the iOS build ships and the one this port was meant to use.

| threads | audio | synthesis | **RTF** |
|---|---|---|---|
| 2 | 24.50 s | 92.43 s | **3.77** |
| 4 | 24.50 s | 95.05 s | **3.88** |
| 6 | 24.50 s | 93.5 s | **3.94** |

Per sentence at 2 threads:

| words | audio | synthesis | RTF |
|---|---|---|---|
| 4 | 1.73 s | 6.46 s | 3.74 |
| 8 | 2.18 s | 8.22 s | 3.78 |
| 12 | 3.70 s | 14.01 s | 3.79 |
| 16 | 4.43 s | 16.74 s | 3.78 |
| 20 | 5.13 s | 19.32 s | 3.77 |
| 26 | 7.35 s | 27.68 s | 3.77 |

**A median sentence takes about sixteen seconds to make and four and a half to
say.** RTF is flat across sentence length, so it is not a start-up cost that
amortises — it is the per-sample rate.

Two things follow, and both matter more than the headline number:

- **More threads do not help.** 2, 4 and 6 land within 5 % of each other, and
  the trend is slightly *downward*. That says the limit is memory bandwidth in
  the int8 kernels, not cores — the graph ends up waiting on the little cores.
  There is no configuration of this model that rescues it.
- **No look-ahead depth fixes RTF > 1.** This is the part worth being plain
  about. A deeper buffer only moves *when* you run out. At 3.8x the engine falls
  2.8 s further behind for every second spoken, without bound. Pre-buffering a
  whole chapter is not a workaround either: the Text is ~25 hours of audio, so
  about 95 hours of synthesis.

So Kokoro is kept in the app as a choice, labelled with what it costs, but it is
not what the reader runs by default.

## 2. sherpa-onnx 2.0 has no phonemiser

The obvious next move is a lighter model, and the obvious lighter models are the
piper VITS voices. They do not work with this version of sherpa, and the reason
is worth recording because it sends you down a blind alley otherwise:

```
WARNING: --vits-data-dir is deprecated and ignored in sherpa-onnx >= v2.0.0.
         Please use GenerationConfig.phoneme_codepoints with an external phonemizer
phoneme_codepoints is empty, no lexicon, and no frontend available.
Failed to convert '...' to token IDs
```

The engine loads the model happily — it reported `has_espeak=1, n_speakers=904,
model_type=vits` — and then returns **zero samples** for every sentence. sherpa
2.0 converts text to tokens from a lexicon or not at all.

This is the same trap `CLAUDE.md` records as 2.2 % of the book's words going
missing on iOS, stated in its general form. It rules out, by inspection of what
each archive ships:

- every `vits-piper-en_US-*` voice (espeak-ng-data, no lexicon)
- `kitten-nano-*` (espeak-ng-data, no lexicon)
- `vits-icefall-en_US-ljspeech-{low,medium}` (espeak-ng-data, no lexicon)

What is left are models with a lexicon (Kokoro) and models that need no
phonemiser at all.

## 3. Supertonic int8 streams

`sherpa-onnx-supertonic-tts-int8-2026-03-06`, 92 MB, 44.1 kHz, 10 voice styles.
It indexes unicode directly through `unicode_indexer.bin`, so there is no
phonemiser and no lexicon in the path at all.

| words | audio | synthesis | RTF |
|---|---|---|---|
| 4 | 1.52 s | 1.07 s | 0.70 |
| 8 | 2.12 s | 1.29 s | 0.61 |
| 12 | 3.25 s | 1.67 s | 0.51 |
| 16 | 4.40 s | 2.01 s | 0.46 |
| 20 | 5.08 s | 2.33 s | 0.46 |
| 26 | 7.37 s | 3.14 s | 0.43 |
| **total** | **23.75 s** | **11.51 s** | **0.48** |

**Worst case 0.70, average 0.48** — about eight times faster than Kokoro, and
comfortably inside real time. The worst case is the *shortest* sentence, which
is the right way round: a short sentence costs little absolute time, and the
look-ahead is three sentences deep.

Engine load is 2.3 s (Kokoro: 6.2 s). Asset extraction is 0.2 s.

Two incidental wins over Kokoro:

- **No dropped words.** Having no lexicon means there is nothing to fall out of.
  The 723 words the Kokoro lexicon does not know — `exists`, `god's`, `created`,
  `illusions` — simply are not a category of problem here.
- **No whine.** The 4800 Hz tone and the 2–3 % DC offset that `ClipCleanup`
  exists to remove are artefacts of the int8 Kokoro vocoder. `ClipCleanup` is
  ported and still applied to Kokoro clips, and deliberately *not* applied to
  Supertonic clips: filtering a clean signal only costs a pass over it.

## 4. Choosing the three voices

A multi-speaker model hands you ids, not names. Supertonic's ten styles carry no
labels at all, so each one was made to read the same line and the median
fundamental frequency of the voiced part was measured by autocorrelation over
40 ms windows, gated on energy so the padding silence cannot drag it down:

| sid | F0 | | sid | F0 |
|---|---|---|---|---|
| 0 | 188 Hz | | 5 | 122 Hz |
| 1 | 235 Hz | | 6 | **95 Hz** |
| 2 | 172 Hz | | 7 | 99 Hz |
| 3 | 200 Hz | | 8 | 121 Hz |
| 4 | **149 Hz** | | 9 | 108 Hz |

Clean separation at about 160 Hz. The three the reader offers are **0** (Clara,
a woman in a middle register rather than the highest), **6** (Arthur, the
deepest of the men) and **4** (Ellis, the highest of them, which is as close to
"young" as pitch alone gets you).

`--ez speakers true` reprints the table.

## 5. Opening the book

The corpus is 2.5 MB of JSON holding 32 chapters, 268 sections and 2,572
paragraphs, which split into **18,495 sentences**.

| step | first launch |
|---|---|
| JSON decode | 1.3 s |
| ICU sentence splitting | 6.0 s |
| writing the cache | 1.1 s |

Six seconds of that is ICU's sentence-break rules run over 1.5 M characters, and
it is inherent — the rules are what put the boundaries in the right places, and
a cheaper regex would move the audio positions with them. Reusing one
`BreakIterator` instead of building 2,572 of them helped, but not enough.

So it is paid once. `BookCache` writes the flattened book out, stamped with the
size of the asset it came from and a format version:

**Later launches read it back in 737 ms.**

## 6. Was the reading gapless?

Measured, not judged. `AudioTrack.getUnderrunCount()` counts every time the
track ran dry; across a run of sentences it must not move.

```
adb shell am start -n com.julianwohlleber.acimreader/.PlaybackCheckActivity --ei from 0 --ei count 6
adb logcat -s ACIMCheck:I
```

Sentences 0–5, Supertonic, on the phone:

```
   0.01s  sentence 0  underruns=0
   8.92s  sentence 1  underruns=0
  11.07s  sentence 2  underruns=0
  14.04s  sentence 3  underruns=0
  18.28s  sentence 4  underruns=0
  22.72s  sentence 5  underruns=0
```

**Zero underruns**, and the boundaries fall 2.15 s, 2.97 s, 4.24 s and 4.44 s
apart, which is the length of those sentences. The hardware's own counter says
nothing stopped between them.
