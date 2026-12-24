"""Run in the Flatpak's sandbox by test.sh, with the version it should be:
downloads Whisper Tiny (44 MB) and transcribes a recording with the package's
whisper.cpp on the processor, as dictation and as Transcribe a File."""
import subprocess
import sys
import threading
from importlib.metadata import version

import gi
gi.require_version("Gtk", "3.0")
gi.require_version("AyatanaAppIndicator3", "0.1")
from gi.repository import AyatanaAppIndicator3, Gtk  # noqa: E402, F401
import dbus  # noqa: E402, F401
import evdev  # noqa: E402, F401
import sounddevice  # noqa: E402, F401  (fails without PortAudio)
from text_to_num import alpha2digit  # noqa: E402
from tuxtalk import (__version__, engine, file_transcribe, libei_ctypes,  # noqa: E402
                     model_helper, voice_detector, whisper_vulkan)
from tuxtalk.installation import get_install_type  # noqa: E402
from tuxtalk.output_backends import LibeiOutputBackend, get_output_backend  # noqa: E402
from tuxtalk.settings_schema import Settings  # noqa: E402

SPEECH = "/app/lib/tuxtalk/speed-check.wav"

# The manifest's TuxTalk is the spec's
assert __version__ == version("tuxtalk") == sys.argv[1], (__version__, sys.argv[1])
assert get_install_type() == "flatpak", get_install_type()
assert isinstance(get_output_backend(), LibeiOutputBackend)
libei_ctypes.load_libei()
assert whisper_vulkan.is_engine_installed("parakeet-v3")
assert whisper_vulkan.vulkan_available()
assert alpha2digit("twenty-five cats", "en") == "25 cats"
voice_detector.load()

if not model_helper.is_model_cached_fast("tiny"):
    reports = []
    done = model_helper.make_model_download_func("tiny")(
        lambda *r: reports.append(r), threading.Event())
    assert done, reports[-3:]
assert model_helper.is_model_cached_fast("tiny")

cfg = Settings(model="tiny", device="cpu", language="en")
speech = file_transcribe.decode(SPEECH).audio
assert abs(len(speech) / 16000 - 11) < 0.1, len(speech)

engine.model = engine.build(cfg)
assert engine.running() == ("tiny", "cpu"), engine.running()
text = engine.transcribe(speech, "en")
print("Dictation:", text)
assert "your country" in text.lower(), text
engine.model.close()

# The runtime's ffmpeg
subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", SPEECH, "/tmp/speech.mp3"], check=True)
files = file_transcribe.load_engine(cfg)
sound = file_transcribe.decode("/tmp/speech.mp3")
assert sound.damaged == 0, sound.damaged
pieces = file_transcribe.transcribe(sound.audio, files)
print("File:", pieces)
assert "your country" in " ".join(p.text for p in pieces).lower(), pieces
files.close()
