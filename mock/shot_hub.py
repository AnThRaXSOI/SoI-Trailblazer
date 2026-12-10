"""Screenshot the hub mockups into mock/shots/. Usage: python -I mock/shot_hub.py (needs playwright + Chrome)."""
import pathlib
from playwright.sync_api import sync_playwright
here = pathlib.Path(__file__).resolve().parent
out = here / "shots"; out.mkdir(exist_ok=True)
with sync_playwright() as p:
    b = p.chromium.launch(channel="chrome")
    pg = b.new_page(viewport={"width": 1280, "height": 1600}, device_scale_factor=1.25)
    pg.goto((here / "hub.html").as_uri())
    for i in (1, 2): pg.locator(f"#h{i}").screenshot(path=str(out / f"soi-hub-redesign-{i}.png"))
    b.close()
