#!/bin/bash
# Installed, TuxTalk transcribes speech on the processor with the package's
# whisper.cpp, through its own code: it downloads Whisper Tiny (44 MB), loads
# it as the dictation service does, and transcribes a recording, and then an
# MP3 of it as Transcribe a File does. Upstream runs the processor on other
# libraries, so this is what tuxtalk-whisper-cpp.patch has to keep working.
set -euo pipefail

# Without weak dependencies, so that a missing hard one shows
dnf -y -q --setopt=install_weak_deps=False install tuxtalk /usr/bin/ffmpeg > /dev/null
python3 -c '
import gi
gi.require_version("Gtk", "3.0")
gi.require_version("AyatanaAppIndicator3", "0.1")
from gi.repository import AyatanaAppIndicator3, Gtk'

export HOME=$WORKDIR
ffmpeg -loglevel error -i /usr/lib64/tuxtalk/speed-check.wav "$WORKDIR/speech.mp3"
ffmpeg -loglevel error -f lavfi -i color=size=64x64:duration=1 "$WORKDIR/silent.mkv"

python3 - "$WORKDIR" <<'PY'
import sys
import threading
from importlib.metadata import version

import sounddevice  # noqa: F401  (fails without PortAudio)
from text_to_num import alpha2digit
from tuxtalk import __version__
from tuxtalk.audio import voice_detector
from tuxtalk.engines import file_transcribe, model_helper, whisper_vulkan
from tuxtalk.install.installation import get_install_type
from tuxtalk.service import engine
from tuxtalk.settings_schema import Settings

folder = sys.argv[1]
assert __version__ == version("tuxtalk"), __version__
assert get_install_type() == "system", get_install_type()
assert whisper_vulkan.is_engine_installed("parakeet-v3")
assert voice_detector.load()
assert alpha2digit("twenty-five cats", "en") == "25 cats"

assert not model_helper.is_model_cached_fast("tiny")
reports = []
done = model_helper.make_model_download_func("tiny")(
    lambda *r: reports.append(r), threading.Event())
assert done, reports[-3:]
assert model_helper.is_model_cached_fast("tiny")

cfg = Settings(model="tiny", device="cpu", language="en")
speech = file_transcribe.decode("/usr/lib64/tuxtalk/speed-check.wav").audio
assert abs(len(speech) / 16000 - 11) < 0.1, len(speech)

engine.model = engine.build(cfg)
assert engine.running() == ("tiny", "cpu"), engine.running()
text = engine.transcribe(speech, "en")
print("Dictation:", text)
assert "your country" in text.lower(), text
engine.model.close()

files = file_transcribe.load_engine(cfg)
sound = file_transcribe.decode(f"{folder}/speech.mp3")
assert sound.damaged == 0, sound.damaged
pieces = file_transcribe.transcribe(sound.audio, files)
print("File:", pieces)
assert "your country" in " ".join(p.text for p in pieces).lower(), pieces
files.close()

for name in ("silent.mkv", "missing.mp3"):
    try:
        file_transcribe.decode(f"{folder}/{name}")
    except file_transcribe.NoSound as e:
        print(f"{name}: {e}")
    else:
        raise AssertionError(name)
PY
