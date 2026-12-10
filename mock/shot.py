"""Screenshot the guide-window mockups into mock/shots/. Usage: python -I mock/shot.py (needs playwright + Chrome)."""
import pathlib
from playwright.sync_api import sync_playwright
here = pathlib.Path(__file__).resolve().parent
out = here / "shots"; out.mkdir(exist_ok=True)
with sync_playwright() as p:
    b = p.chromium.launch(channel="chrome")
    pg = b.new_page(viewport={"width": 1280, "height": 2400}, device_scale_factor=1.5)
    pg.goto((here / "mock.html").as_uri())
    for i in (1, 2, 3, 4): pg.locator(f"#s{i}").screenshot(path=str(out / f"soi-path-mockup-{i}.png"))
    b.close()
