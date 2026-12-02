# Quran data

The app reads `quran.json` from this folder. Source: https://github.com/risan/quran-json (`dist/quran.json`).

Root shape:

```json
{
  "code": 200,
  "status": "OK",
  "data": {
    "surahs": [
      {
        "number": 1,
        "name": "سُورَةُ ٱلْفَاتِحَةِ",
        "englishName": "Al-Faatiha",
        "englishNameTranslation": "The Opening",
        "revelationType": "Meccan",
        "ayahs": [
          { "number": 1, "text": "...", "numberInSurah": 1, "juz": 1, "manzil": 1, "page": 1, "ruku": 1, "hizbQuarter": 1, "sajda": false }
        ]
      }
    ]
  }
}
```

Keep the file name `quran.json`. The app loads it from `assets/data/quran.json`.
