# Moisson Touch — Monster Image Scraper

Scrapes monster portraits from the official Dofus Touch encyclopedia
and merges `img_url` into your `monsters.json`.

---

## Setup (one time)

```bash
pip install playwright
playwright install chromium
```

---

## Files needed in the same folder

```
scrape_monsters.py   ← the scraper
monsters.json        ← your current monster list (copy from assets/data/)
```

---

## Run

```bash
# Test first (only scrapes 1 page, ~96 monsters, takes ~2 min)
python scrape_monsters.py --test

# Full run (all ~1000+ monsters on site, takes ~15-20 min)
python scrape_monsters.py
```

---

## Output

| File | What it is |
|------|-----------|
| `monsters_with_images.json` | Your full list + `img_url` added to each monster |
| `scrape_log.txt` | Which monsters matched and which didn't |

Copy `monsters_with_images.json` → `assets/data/monsters.json` in your Flutter project.

---

## How it works

1. **Phase 1** — Crawls the mosaic list pages (`?display=mosaic&size=96`) and collects every monster card: name, thumbnail URL, and detail page link.
2. **Phase 2** — For any card that didn't have a thumbnail on the list, visits its detail page and grabs the portrait image.
3. **Phase 3** — Matches site names to your JSON names using normalised comparison (strips accents, lowercases, ignores punctuation). Falls back to prefix matching for names with slight differences.

---

## If some monsters don't match

Check `scrape_log.txt` for the unmatched list. Common reasons:
- Name differs slightly between your JSON and the site (e.g. accents, spelling)
- Monster doesn't exist on the Touch encyclopedia (very rare Dofus-only mob)

You can manually add those `img_url` values in `monsters_with_images.json`.

---

## Config (top of scrape_monsters.py)

| Variable | Default | Description |
|----------|---------|-------------|
| `HEADLESS` | `True` | Set `False` to watch the browser |
| `DELAY_MS` | `900` | Delay between requests in ms — don't go below 500 |
| `PAGE_SIZE` | `96` | Items per list page |
