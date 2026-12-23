# Quran credits

| What | Source | Terms |
|---|---|---|
| `App/Quran/quran-uthmani.txt`, `App/Quran/quran-simple-clean.txt` | [Tanzil Project](https://tanzil.net), Uthmani and Simple Clean text, version 1.1 | CC BY 3.0. The files are verbatim copies and must not be changed; the copyright block at the end of each file must stay. A unit test checks the Uthmani file's hash. Updates: <https://tanzil.net/updates/> |
| `App/Quran/quran-meta.json` | Suras, juz, hizb quarters and pages from Tanzil's `quran-data.xml` | CC BY |
| `App/Quran/timings-luhaidan.json` | Ayah timings for محمد اللحيدان (Hafs, 114 suras) from the [mp3quran.net](https://mp3quran.net) public API, read 107 | Public API |
| `App/Quran/timings-khedr.json` | Ayah timings for أحمد خضر (Hafs, 51 suras; the recordings of 7 and 47 are incomplete, so they are left out; the recordings linked by [surahquran.com](https://surahquran.com)). Computed for this project by forced alignment of the audio with the text (torchaudio `MMS_FA`), since none are published | Our own data |
| `App/Fonts/AmiriQuran-Regular.ttf` | [Amiri Quran](https://github.com/aliftype/amiri) | SIL OFL 1.1 (`OFL-AmiriQuran.txt`) |

Recitations are streamed or downloaded by the app from mp3quran.net and archive.org. They are never committed to this repository.
