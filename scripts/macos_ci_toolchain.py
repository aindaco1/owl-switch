"""Select the newest stable Xcode 27 installed on a GitHub macOS runner."""
import os
from pathlib import Path
import re
import subprocess

TARGET = "26.0"


def latest_xcode(applications):
    candidates = {}
    for app in applications.glob("Xcode_27*.app"):
        match = re.fullmatch(r"Xcode_(27(?:\.\d+){0,2})\.app", app.name)
        developer = app / "Contents/Developer"
        if match and developer.is_dir() and not re.search(r"beta|preview|_rc", app.resolve().name, re.I):
            candidates[tuple(map(int, match[1].split(".")))] = developer
    if not candidates:
        raise ValueError("No stable Xcode 27 installation on this runner")
    return candidates[max(candidates)]


if __name__ == "__main__":
    directory = latest_xcode(Path("/Applications"))
    version = subprocess.check_output(["xcodebuild", "-version"], text=True,
                                      env={**os.environ, "DEVELOPER_DIR": str(directory)}).splitlines()[0]
    if not re.fullmatch(r"Xcode 27(?:\.\d+){0,2}", version):
        raise ValueError(f"Unexpected Xcode version: {version}")
    print(f"DEVELOPER_DIR={directory}")
    print(f"OWL_MACOS_TARGET={TARGET}")
    print(f"OWL_BUILD_XCODE={version}")
