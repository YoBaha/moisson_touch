"""
Moisson Touch — Monster Image Scraper
======================================
Scrapes https://www.dofus-touch.com/fr/mmorpg/encyclopedie/monstres
and merges img_url into monsters.json.

SETUP (run once):
    pip install playwright
    playwright install chromium

RUN:
    python scrape_monsters.py

    # Test first (only scrapes page 1 of the list):
    python scrape_monsters.py --test

OUTPUT:
    monsters_with_images.json   → drop into Flutter assets/data/
    scrape_log.txt              → match report
"""

import asyncio
import json
import re
import sys
import unicodedata
from pathlib import Path

from playwright.async_api import async_playwright, TimeoutError as PWTimeout

# ─── Config ───────────────────────────────────────────────────────────────────
BASE_URL     = "https://www.dofus-touch.com/fr/mmorpg/encyclopedie/monstres"
INPUT_JSON   = "monsters.json"
OUTPUT_JSON  = "monsters_with_images.json"
LOG_FILE     = "scrape_log.txt"
PAGE_SIZE    = 96      # items per list page (96 is the max the site allows)
DELAY_MS     = 900     # polite delay between requests — don't go lower
HEADLESS     = True    # set False to watch the browser (good for debugging)
TEST_MODE    = "--test" in sys.argv  # only scrapes 1 list page

# ─── Helpers ──────────────────────────────────────────────────────────────────
def norm(name: str) -> str:
    """Lowercase + strip accents + collapse non-alpha to spaces."""
    s = unicodedata.normalize("NFKD", name)
    s = "".join(c for c in s if not unicodedata.combining(c))
    s = s.lower()
    s = re.sub(r"[^a-z0-9]+", " ", s)
    return s.strip()


def best_match(target_norm: str, site_lookup: dict) -> dict | None:
    """Try exact → prefix (3 words) → prefix (2 words)."""
    if target_norm in site_lookup:
        return site_lookup[target_norm]
    words = target_norm.split()
    for n in (3, 2):
        prefix = " ".join(words[:n])
        hit = next((v for k, v in site_lookup.items() if k.startswith(prefix)), None)
        if hit:
            return hit
    return None


# ─── Main scraper ─────────────────────────────────────────────────────────────
async def scrape():
    monsters = json.loads(Path(INPUT_JSON).read_text(encoding="utf-8"))
    print(f"Loaded {len(monsters)} monsters from {INPUT_JSON}")
    if TEST_MODE:
        print("⚡ TEST MODE — only scraping 1 list page\n")

    site_monsters: list[dict] = []  # {name, norm, img_url, page_url}

    async with async_playwright() as pw:
        browser = await pw.chromium.launch(headless=HEADLESS)
        ctx = await browser.new_context(
            locale="fr-FR",
            user_agent=(
                "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
                "AppleWebKit/537.36 (KHTML, like Gecko) "
                "Chrome/124.0.0.0 Safari/537.36"
            ),
            viewport={"width": 1280, "height": 900},
        )
        page = await ctx.new_page()

        # ── PHASE 1: crawl list pages ─────────────────────────────────────────
        print("── Phase 1: list pages ──────────────────────────────────────────")
        list_page = 1
        total = 0

        while True:
            url = f"{BASE_URL}?display=mosaic&page={list_page}&size={PAGE_SIZE}&sort=1D"
            print(f"  Page {list_page}: {url}")

            try:
                await page.goto(url, wait_until="domcontentloaded", timeout=30_000)
                await page.wait_for_timeout(DELAY_MS)
            except PWTimeout:
                print(f"  ⚠ Timeout — stopping list crawl.")
                break

            # ── Extract cards ──────────────────────────────────────────────────
            # The Ankama encyclopedia mosaic uses:
            #   ul.ak-list-container > li.ak-list-element
            #     > a[href]
            #       > .ak-list-element-image > img    (thumbnail)
            #       > .ak-list-element-content
            #           > .ak-list-element-name       (monster name)
            #           > .ak-list-element-type       (Monstre / Archi-Monstre / Gardien)
            cards = await page.query_selector_all("li.ak-list-element")

            if not cards:
                # Fallback: mosaic grid uses div cards on some page variants
                cards = await page.query_selector_all(".ak-container .col-sm-3, .ak-mosaic-element")

            if not cards:
                print(f"  → 0 cards found — probably past last page.")
                break

            found_this_page = 0
            for card in cards:
                try:
                    link = await card.query_selector("a")
                    href = await link.get_attribute("href") if link else None

                    name_el = (
                        await card.query_selector(".ak-list-element-name")
                        or await card.query_selector(".ak-title")
                        or await card.query_selector("span.title")
                    )
                    name = (await name_el.inner_text()).strip() if name_el else ""
                    if not name and link:
                        # Fallback: read text of the link
                        name = (await link.inner_text()).split("\n")[0].strip()

                    img_el = await card.query_selector("img")
                    img_src = None
                    if img_el:
                        img_src = (
                            await img_el.get_attribute("src")
                            or await img_el.get_attribute("data-src")
                        )
                        if img_src and img_src.startswith("//"):
                            img_src = "https:" + img_src

                    if href and name:
                        full_url = (
                            href if href.startswith("http")
                            else f"https://www.dofus-touch.com{href}"
                        )
                        site_monsters.append({
                            "name":     name,
                            "norm":     norm(name),
                            "img_url":  img_src,
                            "page_url": full_url,
                        })
                        found_this_page += 1
                except Exception:
                    pass

            total += found_this_page
            print(f"  → {found_this_page} cards (total: {total})")

            if TEST_MODE or found_this_page < 20:
                break  # test mode or last page

            list_page += 1
            await page.wait_for_timeout(DELAY_MS)

        print(f"\n  Phase 1 done: {len(site_monsters)} monsters found\n")

        # ── PHASE 2: detail pages for cards missing thumbnails ─────────────────
        need_detail = [m for m in site_monsters if not m.get("img_url")]
        print(f"── Phase 2: detail pages ({len(need_detail)} missing thumbnails) ──")

        for i, sm in enumerate(need_detail):
            try:
                await page.goto(sm["page_url"], wait_until="domcontentloaded", timeout=20_000)
                await page.wait_for_timeout(600)

                # Ankama detail page portrait selectors (in priority order)
                img_el = await page.query_selector(
                    ".ak-encyclo-detail-illu img, "
                    ".ak-encyclo-detail-portrait img, "
                    ".ak-monster-illu img, "
                    "figure.ak-figure img, "
                    ".ak-panel-content img"
                )
                if img_el:
                    src = (
                        await img_el.get_attribute("src")
                        or await img_el.get_attribute("data-src") or ""
                    )
                    if src.startswith("//"):
                        src = "https:" + src
                    sm["img_url"] = src or None

                if (i + 1) % 10 == 0:
                    print(f"  {i + 1}/{len(need_detail)} done")

            except Exception as e:
                print(f"  ⚠ {sm['name']}: {e}")

            await page.wait_for_timeout(DELAY_MS)

        await browser.close()

    # ── PHASE 3: match site monsters → your JSON ───────────────────────────────
    print("\n── Phase 3: matching ────────────────────────────────────────────────")
    site_lookup = {sm["norm"]: sm for sm in site_monsters}

    matched = unmatched = 0
    unmatched_names = []

    for m in monsters:
        hit = best_match(norm(m["name"]), site_lookup)
        if hit and hit.get("img_url"):
            m["img_url"] = hit["img_url"]
            matched += 1
        else:
            m.setdefault("img_url", None)
            unmatched += 1
            unmatched_names.append(m["name"])

    # ── Write output ───────────────────────────────────────────────────────────
    Path(OUTPUT_JSON).write_text(
        json.dumps(monsters, ensure_ascii=False, indent=2),
        encoding="utf-8"
    )

    log = [
        "=== Moisson Touch Scrape Log ===",
        f"Your monsters  : {len(monsters)}",
        f"Site monsters  : {len(site_monsters)}",
        f"Matched        : {matched}",
        f"Unmatched      : {unmatched}",
        "",
        "--- Unmatched (your monsters not found on site) ---",
        *[f"  {n}" for n in sorted(unmatched_names)],
    ]
    Path(LOG_FILE).write_text("\n".join(log), encoding="utf-8")

    print(f"\n{'✅' if not TEST_MODE else '🧪'} Done!")
    print(f"   Matched   : {matched} / {len(monsters)}")
    print(f"   Unmatched : {unmatched}")
    print(f"   → {OUTPUT_JSON}")
    print(f"   → {LOG_FILE}")
    if unmatched_names:
        print(f"\n   First few unmatched:")
        for n in unmatched_names[:10]:
            print(f"     • {n}")
        print(f"   (see {LOG_FILE} for full list)")


if __name__ == "__main__":
    asyncio.run(scrape())
