import struct
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import macos_demo_media


def make_png(path: Path, width: int, height: int) -> Path:
    data = macos_demo_media.PNG_SIGNATURE + struct.pack(">I4s", 13, b"IHDR") + struct.pack(">II", width, height) + b"\x08\x06\x00\x00\x00"
    path.write_bytes(data)
    return path


class ScreenshotNameTests(unittest.TestCase):
    def test_screenshot_name(self):
        self.assertEqual(macos_demo_media.screenshot_name("home", "welcome", "dark"), "macos-home-welcome-dark.png")
        self.assertEqual(macos_demo_media.screenshot_name("home", "welcome", "light"), "macos-home-welcome-light.png")


class MacosScenesTests(unittest.TestCase):
    def test_returns_thirteen_macos_scenes(self):
        scenes = [{"id": f"scene-{i}", "platforms": ["macos"], "checkpoints": []} for i in range(13)]
        scenes.append({"id": "ios-only", "platforms": ["ios"], "checkpoints": []})
        self.assertEqual(len(macos_demo_media.macos_scenes({"scenes": scenes})), 13)

    def test_rejects_tour_without_macos_scenes(self):
        with self.assertRaises(ValueError):
            macos_demo_media.macos_scenes({"scenes": [{"id": "x", "platforms": ["ios"]}]})


class PngDimensionsTests(unittest.TestCase):
    def test_reads_generated_png(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = make_png(Path(tmp) / "test.png", 640, 480)
            self.assertEqual(macos_demo_media.png_dimensions(path), (640, 480))

    def test_rejects_invalid_data(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "bad.png"
            path.write_bytes(b"not a png at all, definitely invalid data")
            with self.assertRaises(ValueError):
                macos_demo_media.png_dimensions(path)


if __name__ == "__main__":
    unittest.main()
