# TuxTalk, a voice dictation app, built from source and running all of its
# speech models on whisper.cpp.
#
# Upstream's own RPM unpacks its x86_64 AppImage into /opt. There, the
# processor runs Whisper on faster-whisper (CTranslate2) and Parakeet on
# onnx-asr, neither of which Fedora packages, and the graphics card runs both
# on a whisper.cpp with Vulkan that TuxTalk downloads, for x86_64 only. Here
# that whisper.cpp is built into the package and runs the models on the
# processor too, so nothing but models is downloaded for dictation, and
# aarch64 works. CUDA, which only CTranslate2 uses, is left out; NVIDIA cards
# work through Vulkan.
#
# The whisper package's build is not used: TuxTalk needs its own patches to
# whisper.cpp (vulkan-engine-patches/ in its source), which add functions to
# libparakeet and a key to whisper-server, and calls libparakeet's functions
# as one version declares them. Keep whisper_cpp_version at the
# ENGINE_VERSION of src/tuxtalk/engines/whisper_vulkan.py; %%prep checks it.

%global whisper_cpp_version 1.9.5
# The voice detector's model, which TuxTalk otherwise downloads on first start:
# keep it at the MODEL_URL of src/tuxtalk/audio/voice_detector.py; %%prep checks
# its checksum
%global silero_vad_commit 5cd7945676eb32225748052e2e6a0580e4686a08
# Private, as the whisper package's; tuxtalk-whisper-cpp.patch names it
%global enginedir %{_libdir}/%{name}

# The private libraries must not provide their sonames, which would satisfy
# other packages' dependencies on Fedora's builds of them; so the programs,
# in the same package, do not require them either
%global __provides_exclude_from ^%{enginedir}/.*$
%global __requires_exclude ^lib(whisper|parakeet|ggml|ggml-base)\\.so.*$

%global appid io.github.ronb1964.TuxTalk

Name:           tuxtalk
Version:        0.30.0
Release:        1%{?dist}
Summary:        Offline voice dictation: hold a key, talk, and your words are typed

# TuxTalk, whisper.cpp, ggml and the Silero VAD model (models/silero_vad.onnx)
# are MIT, the emoji font (fonts/tuxtalk-emoji.ttf) is OFL-1.1 and the
# AppStream metadata CC0-1.0. Of the libraries in whisper.cpp's programs,
# miniaudio.h is MIT-0 or Unlicense, stb_vorbis.c MIT or Unlicense, and the
# others (httplib.h, json.hpp) MIT.
License:        MIT AND OFL-1.1 AND CC0-1.0 AND (MIT-0 OR Unlicense) AND (MIT OR Unlicense)
URL:            https://github.com/ronb1964/TuxTalk
Source0:        %{url}/archive/v%{version}/%{name}-%{version}.tar.gz
Source1:        https://github.com/ggml-org/whisper.cpp/archive/v%{whisper_cpp_version}/whisper.cpp-%{whisper_cpp_version}.tar.gz
Source2:        https://github.com/snakers4/silero-vad/raw/%{silero_vad_commit}/src/silero_vad/data/silero_vad_16k_op15.onnx

# Use the package's whisper.cpp, and for the processor too; decode the files
# to transcribe with the ffmpeg command instead of PyAV; offer Vulkan on
# Apple's graphics
Patch0:         tuxtalk-whisper-cpp.patch
# The optional AI engine, llama.cpp's own build, which TuxTalk downloads when
# an AI feature is turned on: take the arm64 one on aarch64
Patch1:         tuxtalk-aarch64-ai-engine.patch

ExclusiveArch:  x86_64 aarch64

BuildRequires:  cmake
BuildRequires:  curl
BuildRequires:  desktop-file-utils
BuildRequires:  gcc-c++
BuildRequires:  glslc
BuildRequires:  libappstream-glib
BuildRequires:  python3-devel
# Also generated from the Python metadata, but stated here so that the build
# is staged after this repository's text2num
BuildRequires:  python3-text2num
BuildRequires:  spirv-headers-devel
BuildRequires:  vulkan-headers
BuildRequires:  vulkan-loader-devel
# For the import check
BuildRequires:  gobject-introspection
BuildRequires:  gtk3
BuildRequires:  libayatana-appindicator-gtk3
BuildRequires:  python3-cairo
BuildRequires:  python3-dbus
BuildRequires:  python3-gobject

Provides:       bundled(whisper-cpp) = %{whisper_cpp_version}

# Typelibs and modules the Python metadata does not name. GTK's typelib needs
# gobject-introspection's xlib one, which gtk3 does not require
Requires:       gobject-introspection
Requires:       gtk3
Requires:       hicolor-icon-theme
Requires:       libayatana-appindicator-gtk3
Requires:       python3-cairo
Requires:       python3-dbus
Requires:       python3-gobject
# Sets up the hotkey helper, through pkexec
Requires:       polkit
# The microphone: loaded by python3-sounddevice, which does not require it
Requires:       portaudio
# Pastes through the clipboard
Requires:       wl-clipboard
# The Vulkan engine needs a driver to use the GPU; without one TuxTalk uses
# the processor
Recommends:     mesa-vulkan-drivers
# Transcribe a File; ffmpeg-free or ffmpeg
Recommends:     /usr/bin/ffmpeg
# pactl: turns other sound down and sets the microphone's volume
Recommends:     pulseaudio-utils
# The tray icon on GNOME, where TuxTalk otherwise offers an extension of its own
Recommends:     (gnome-shell-extension-appindicator if gnome-shell)

%description
TuxTalk is voice dictation for Linux. Hold F8, talk and let go, and the words
are typed where the cursor is, in any application, under Wayland or X11.

It runs NVIDIA's Parakeet and OpenAI's Whisper models offline, on the GPU
through Vulkan or on the processor. The models are downloaded on first start.

%prep
%autosetup -p1 -n TuxTalk-%{version} -a1
grep -q '^ENGINE_VERSION = "%{whisper_cpp_version}"' src/tuxtalk/engines/whisper_vulkan.py
grep -q '"%{enginedir}"' src/tuxtalk/engines/whisper_vulkan.py
install -pm 0644 %{SOURCE2} src/tuxtalk/models/silero_vad.onnx
grep -q "^MODEL_SHA256 = \"$(sha256sum < %{SOURCE2} | cut -d' ' -f1)\"" src/tuxtalk/audio/voice_detector.py
for patch in vulkan-engine-patches/*.patch; do
    patch -p1 --fuzz=0 -d whisper.cpp-%{whisper_cpp_version} < "$patch"
done
# dnf updates the package: do not check for upstream releases by default
sed -i 's/^\(    auto_check_updates: bool = \)True /\1False/' src/tuxtalk/settings_schema.py
grep -q '^    auto_check_updates: bool = False' src/tuxtalk/settings_schema.py
# The AppImage's command
sed -i 's/^Exec=AppRun/Exec=tuxtalk/' %{appid}.desktop
# Modules' shebangs; the command is the entry point
find src -name '*.py' -exec sed -i '1{/^#!/d}' {} +
cp -p src/tuxtalk/fonts/LICENSE LICENSE.emoji-font
cp -p src/tuxtalk/models/LICENSE LICENSE.silero-vad
cp -p whisper.cpp-%{whisper_cpp_version}/LICENSE LICENSE.whisper.cpp

%generate_buildrequires
%pyproject_buildrequires

%build
%pyproject_wheel

# As vulkan-engine-container.sh. GGML_NATIVE would tune the build for the
# build machine's CPU; a CPU backend for each level of features is built
# instead, from which ggml picks at runtime.
pushd whisper.cpp-%{whisper_cpp_version}
%cmake \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_BUILD_WITH_INSTALL_RPATH=ON \
    -DCMAKE_INSTALL_RPATH=%{enginedir} \
    -DWHISPER_BUILD_TESTS=OFF \
    -DWHISPER_BUILD_EXAMPLES=ON \
    -DWHISPER_BUILD_SERVER=ON \
    -DGGML_NATIVE=OFF \
    -DGGML_BACKEND_DL=ON \
    -DGGML_BACKEND_DIR=%{enginedir} \
    -DGGML_CPU_ALL_VARIANTS=ON \
    -DGGML_VULKAN=ON
%cmake_build --target whisper-server whisper-cli parakeet-cli
popd

%install
%pyproject_install
%pyproject_save_files -l tuxtalk

install -d %{buildroot}%{enginedir}
pushd whisper.cpp-%{whisper_cpp_version}
install -pm 0755 %{_vpath_builddir}/bin/{whisper-server,whisper-cli,parakeet-cli} \
    %{buildroot}%{enginedir}/
find %{_vpath_builddir} -name 'lib*.so*' -exec cp -a -t %{buildroot}%{enginedir} {} +
# The speed check's sample (JFK, 1961, public domain)
install -pm 0644 samples/jfk.wav %{buildroot}%{enginedir}/speed-check.wav
popd

desktop-file-install --dir=%{buildroot}%{_datadir}/applications %{appid}.desktop
install -Dpm 0644 icons/OFFICIAL_ICON_DO_NOT_CHANGE.svg \
    %{buildroot}%{_datadir}/icons/hicolor/scalable/apps/%{appid}.svg
install -Dpm 0644 %{appid}.appdata.xml %{buildroot}%{_metainfodir}/%{appid}.metainfo.xml

%check
desktop-file-validate %{buildroot}%{_datadir}/applications/%{appid}.desktop
appstream-util validate-relax --nonet %{buildroot}%{_metainfodir}/%{appid}.metainfo.xml
# The rest of the modules need a display, a session bus or an audio device
%pyproject_check_import -t
%{py3_test_envvars} %{python3} -c 'import tuxtalk.engines.whisper_vulkan, \
    tuxtalk.engines.model_helper, tuxtalk.engines.parakeet_gpu, tuxtalk.parakeet_gpu_worker, \
    tuxtalk.engines.file_transcribe'
# The voice detector loads its model from the package
%{py3_test_envvars} %{python3} -c 'from tuxtalk.audio import voice_detector; \
    assert voice_detector.load()'
ls %{buildroot}%{enginedir}/libggml-cpu-*.so %{buildroot}%{enginedir}/libggml-vulkan.so
# The functions TuxTalk's patches add, and what they promise of whisper-server,
# which transcribes with a tiny test model
nm -D %{buildroot}%{enginedir}/libparakeet.so | grep -w parakeet_set_word_boost
nm -D %{buildroot}%{enginedir}/libparakeet.so | grep -w parakeet_set_held_pieces
bash ./scripts/vulkan-engine-check.sh %{buildroot}%{enginedir} \
    whisper.cpp-%{whisper_cpp_version}/models/for-tests-ggml-tiny.bin

# TuxTalk's first run sets up a hotkey helper, with a systemd service, and
# udev rules outside the package: remove them with it, as upstream's RPM does
# (packaging/before-remove.sh)
%preun
if [ $1 -eq 0 ]; then
    systemctl disable --now tuxtalk-hotkeys.service > /dev/null 2>&1 || :
    rm -f /etc/systemd/system/tuxtalk-hotkeys.service \
        /usr/local/libexec/tuxtalk/tuxtalk-hotkeys \
        /etc/udev/rules.d/70-tuxtalk-uinput.rules \
        /etc/udev/rules.d/99-talktype-uinput.rules || :
    rmdir /usr/local/libexec/tuxtalk 2> /dev/null || :
    systemctl daemon-reload > /dev/null 2>&1 || :
    udevadm control --reload-rules > /dev/null 2>&1 || :
    udevadm trigger --action=change --sysname-match=uinput > /dev/null 2>&1 || :
fi

%files -f %{pyproject_files}
%license LICENSE.emoji-font LICENSE.silero-vad LICENSE.whisper.cpp
%doc README.md CHANGELOG.md
%{_bindir}/tuxtalk
%{enginedir}/
%{_datadir}/applications/%{appid}.desktop
%{_datadir}/icons/hicolor/scalable/apps/%{appid}.svg
%{_metainfodir}/%{appid}.metainfo.xml

%changelog
* Sat Jan 02 2027 Martin Rixham - 0.30.0-1
- Update to 0.30.0
- Package the voice detector's model, no longer in TuxTalk's source

* Tue Dec 22 2026 Martin Rixham - 0.29.0-1
- Update to 0.29.0

* Sat Dec 19 2026 Martin Rixham - 0.28.0-1
- Initial package
