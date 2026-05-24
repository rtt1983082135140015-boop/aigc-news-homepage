# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Personal homepage + daily AIGC news aggregator. Fetches RSS from 5 AI/tech sources, translates English summaries to Chinese, and renders them on a static dark-themed page.

## Project structure

- `index.html` — Main page. Renders news cards from `window.__AIGC_NEWS__` (inline JS fallback for `file://` compatibility) or fetches `data/news.json` when served over HTTP.
- `tetris.html` — Standalone Tetris game, linked from the main page.
- `scripts/update-aigc-news.ps1` — RSS fetcher. Pulls from Hugging Face, OpenAI, MIT News, arXiv, TechCrunch; outputs sorted/truncated JSON; invokes the Python translator; generates `data/news.js`.
- `scripts/translate-news.py` — Uses `deep_translator.GoogleTranslator` to add `summaryCn` fields to `news.json`. Skips items that already have a Chinese summary (length > 10).
- `data/news.json` — Generated news data (`updatedAt` + `items[]` with title, summary, summaryCn, link, source, published).
- `data/news.js` — `window.__AIGC_NEWS__ = {...}` copy of the JSON payload for `file://` protocol support.

## Commands

```powershell
# Fetch latest news + translate + regenerate data files
powershell -ExecutionPolicy Bypass -File "scripts/update-aigc-news.ps1"

# Run translator on existing news.json
python scripts/translate-news.py data/news.json
```

## Dependencies

- **PowerShell 5.1+** for RSS fetching (no external modules).
- **Python 3** with `deep_translator` package (`pip install deep_translator`) for translation. The PowerShell script gracefully degrades if Python is unavailable.

## Data format

News items follow this shape in `news.json` / `news.js`:

```json
{
  "updatedAt": "ISO-8601 UTC",
  "items": [
    {
      "title": "string",
      "summary": "English excerpt (max ~400 chars)",
      "summaryCn": "Chinese translation",
      "link": "URL",
      "source": "RSS feed name",
      "published": "ISO-8601 UTC or null"
    }
  ]
}
```

The main page renders `summaryCn` if available, falling back to English `summary`. Both `news.json` and `news.js` are generated files — do not edit them by hand.
