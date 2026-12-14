"""로컬 Chrome으로 캐러셀을 1080×1350 PNG로 내보내요."""

import argparse
from pathlib import Path
import subprocess
import tempfile


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("slides", nargs="*", metavar="SLIDE")
    parser.add_argument(
        "--chrome",
        default="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    )
    args = parser.parse_args()
    if any(slide not in {"01", "02", "03", "04", "05", "06"} for slide in args.slides):
        parser.error("장 번호는 01, 02, 03, 04, 05, 06 중에서 선택해요.")
    root = Path(__file__).resolve().parent
    output = root / "exports"
    output.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="tomatalk-sns-") as profile:
        for slide in args.slides or ["01", "02", "03", "04", "05", "06"]:
            destination = output / f"slide-{slide}.png"
            result = subprocess.run(
                [
                    args.chrome,
                    "--headless",
                    "--disable-gpu",
                    "--no-first-run",
                    "--no-default-browser-check",
                    f"--user-data-dir={profile}",
                    "--hide-scrollbars",
                    "--force-device-scale-factor=1",
                    "--window-size=1080,1350",
                    "--timeout=5000",
                    f"--screenshot={destination}",
                    f"{(root / 'index.html').as_uri()}?slide={slide}",
                ],
                capture_output=True,
                text=True,
                timeout=30,
            )
            if result.returncode:
                raise RuntimeError(result.stderr)
            print(destination)


if __name__ == "__main__":
    main()
