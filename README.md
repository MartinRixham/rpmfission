# RPMFission

Source builds of software packaged as RPMs for the supported Fedora
releases, on x86_64 and aarch64. The aarch64 builds also serve Fedora Asahi
Remix on Apple Silicon Macs. They are built on GitHub Actions and served as a dnf repository from
GitHub Pages.

## Using the repository

```sh
sudo dnf config-manager addrepo --from-repofile=https://martinrixham.github.io/rpmfission/rpmfission.repo
sudo dnf install zellij
```

The packages and the repository metadata are signed. dnf asks you to accept
the key the first time you install from the repository. If you added the repository before signing began, add it again
with `--overwrite` so that dnf checks the signatures.

On Fedora Asahi Remix the same commands work: the Remix is Fedora's aarch64
release, so dnf picks the `fedora-$releasever-aarch64` repository. Its 16K
page kernel needs nothing special from these packages, except yazi's jemalloc,
which is built for pages of up to 64K.

The repository has priority 90, ahead of the default 99. Where another
repository, such as RPM Fusion, has a package of the same name, dnf takes this
repository's. Its metadata expires after 6 hours, so dnf sees new builds the
same day. If you added the repository before these were set, add it again with
`--overwrite`.

## Packages

`intel-media-driver` and `mesa-freeworld` are x86_64 only, and
`avd-fw-freeworld` and `fairydust-kernel` (Fedora Asahi Remix),
`gstreamer1-plugins-bad-free` and `mesa` are aarch64 only. On aarch64, `ffmpeg` has no libvmaf or Intel Quick Sync Video,
which Fedora builds for x86_64 only.

| Package | Upstream |
| ------- | -------- |
| [astronvim](astronvim/astronvim.spec) (AstroNvim as the system-wide Neovim config) | https://astronvim.com |
| [avd-fw-freeworld](avd-fw-freeworld/avd-fw-freeworld.spec) | https://github.com/AsahiLinux/avd-fw |
| [bdnf](bdnf/bdnf.spec) (Bold DNF, a terminal UI for dnf) | https://github.com/martinrixham/bold-dnf |
| [cheesemake](cheesemake/cheesemake.spec) (declarative build tool for C and C++; the command is `cmk`) | https://github.com/martinrixham/cheesemake |
| [dnfseek](dnfseek/dnfseek.spec) (fzf package browser for dnf; fixed for dnf5, and dnf confirms each change) | https://github.com/OmarHesham2356/dnfseek |
| [droid-sans-mono-nerd-fonts](droid-sans-mono-nerd-fonts/droid-sans-mono-nerd-fonts.spec) | https://github.com/ryanoasis/nerd-fonts |
| [fairydust-kernel](fairydust-kernel/fairydust-kernel.spec) (Asahi's `kernel-16k`, with DisplayPort over USB-C) | https://github.com/AsahiLinux/linux |
| [ffmpeg](ffmpeg/ffmpeg.spec) (Fedora 45 and later) | https://ffmpeg.org/ |
| [ffmpeg8](ffmpeg8/ffmpeg8.spec) (`ffmpeg` 8 for Fedora 44) | https://ffmpeg.org/ |
| [gmail-mailto](gmail-mailto/gmail-mailto.spec) (Gmail as the mail app for `mailto:` links) | (this repository) |
| [gstreamer1-plugins-bad-free](gstreamer1-plugins-bad-free/gstreamer1-plugins-bad-free.spec) (Fedora's, with a fix) | https://gstreamer.freedesktop.org/ |
| [intel-media-driver](intel-media-driver/intel-media-driver.spec) | https://github.com/intel/media-driver |
| [language-server-client](language-server-client/language-server-client.spec) (code editor that uses language servers; the command is `lsc`) | https://github.com/martinrixham/language-server-client |
| [mdhero](mdhero/mdhero.spec) (Markdown viewer and editor; dnf updates it, so its own update check is dropped) | https://github.com/vaibhav-kakde-in/mdhero |
| [mesa](mesa/mesa.spec) (Fedora's, with a fix; [mesa-fedora44](mesa-fedora44/mesa-fedora44.spec) for Fedora 44) | https://mesa3d.org/ |
| [mesa-freeworld](mesa-freeworld/mesa-freeworld.spec) | https://mesa3d.org/ |
| [mozilla-vpn](mozilla-vpn/mozilla-vpn.spec) | https://github.com/mozilla-mobile/mozilla-vpn-client |
| [mullvad-containers](mullvad-containers/mullvad-containers.spec) (Mullvad servers in Multi-Account Containers; conflicts with `mozilla-vpn`) | (this repository) |
| [pywhispercpp](pywhispercpp/pywhispercpp.spec) (Fedora's, built against `whisper`) | https://github.com/absadiki/pywhispercpp |
| [resvg](resvg/resvg.spec) | https://github.com/linebender/resvg |
| [rpmfission-image-trust](rpmfission-image-trust/rpmfission-image-trust.spec) (signature policy for the Silverblue image) | (this repository) |
| [text2num](text2num/text2num.spec) (Python module, for `tuxtalk`) | https://github.com/allo-media/text2num |
| [tomesole](tomesole/tomesole.spec) (Library Genesis client) | https://github.com/ChrisThoma/tomesole |
| [tui-torrent](tui-torrent/tui-torrent.spec) | https://github.com/QuintenWiggill/tui-torrent |
| [tuxtalk](tuxtalk/tuxtalk.spec) (voice dictation, built from source to run on whisper.cpp alone) | https://github.com/ronb1964/TuxTalk |
| [video-drivers](video-drivers/video-drivers.spec) | (metapackages) |
| [whisper](whisper/whisper.spec) (whisper.cpp, accelerated with Vulkan) | https://github.com/ggml-org/whisper.cpp |
| [wtf](wtf/wtf.spec) (information dashboard for the terminal; the command is `wtfutil`) | https://github.com/wtfutil/wtf |
| [x264](x264/x264.spec) | https://code.videolan.org/videolan/x264 |
| [x265](x265/x265.spec) | https://bitbucket.org/multicoreware/x265_git |
| [yazi](yazi/yazi.spec) | https://github.com/sxyazi/yazi |
| [zellij](zellij/zellij.spec) | https://github.com/zellij-org/zellij |
| [zellij-toolbox](zellij-toolbox/zellij-toolbox.spec) (runs `zellij` in a container) | (this repository) |

### FFmpeg and hardware video acceleration

`ffmpeg` has every codec, x264, x265 and all of FFmpeg's hardware APIs. It
replaces Fedora's `ffmpeg-free` and RPM Fusion's `ffmpeg`, with the same
library sonames, so every application that links FFmpeg gets the codecs. Each
release gets the FFmpeg major version Fedora ships for it: 8 for Fedora 44
(from `ffmpeg8/`) and 9 for Fedora 45 (from `ffmpeg/`), under the same package
names:

```sh
sudo dnf swap ffmpeg-free ffmpeg --allowerasing
# or, replacing RPM Fusion's build of the same version
sudo dnf reinstall ffmpeg ffmpeg-libs libavdevice x264-libs x265-libs
```

Fedora's video drivers leave out H.264, H.265 and VC-1. The `video-drivers`
packages install full builds, which take precedence over Fedora's:

| Package | Installs |
| ------- | -------- |
| `video-drivers-intel` | `intel-media-driver` (VA-API, Broadwell and newer) and the Quick Sync runtimes |
| `video-drivers-amd` | `mesa-va-drivers-freeworld` (VA-API for radeonsi, r600 and nouveau) |
| `video-drivers-nvidia` | `libva-nvidia-driver`; NVDEC/NVENC need NVIDIA's proprietary driver, from RPM Fusion |
| `video-drivers-apple` | `avd-fw-freeworld` (video decoder firmware for Apple Silicon Macs, on Fedora Asahi Remix) |
| `video-drivers` | all of the above for the architecture: Intel, AMD and NVIDIA on x86_64, Apple on aarch64 |

Install the one for your GPU, or `video-drivers` for any GPU (drivers for
absent hardware are not loaded), and check with `vainfo` from `libva-utils`.

On Apple Silicon, the firmware is Asahi's, built with H.264 and H.265, which
Asahi's own `avd-fw` package leaves out. It replaces that package
(`sudo dnf swap avd-fw video-drivers-apple` where it is installed), and the
decoder starts after a reboot. It is a V4L2 decoder rather than VA-API:
GStreamer applications use it through the `v4l2codecs` plugin, but FFmpeg, and
so mpv, Firefox and Chromium, does not support it yet. Check for the decoder
with `v4l2-ctl --list-devices` from `v4l-utils`.

`gstreamer1-plugins-bad-free` is Fedora's package with a fix to that plugin:
Fedora's gives the frames the padded size of the decoder's buffers, so
`videoconvert` squashes 1080p video by 8 lines. `mesa` is Fedora's Mesa with a
fix to Honeykrisp, the Vulkan driver, which misplaced the colour of those
frames in GTK's Vulkan renderer (a green band across the top in GNOME's video
player). Both follow Fedora's version like `mesa-freeworld`. Fedora's dnf
does not change a package's vendor on upgrade, so `video-drivers-apple`
installs a vendor change policy (`/usr/share/dnf5/vendors.d/rpmfission.conf`)
that lets dnf replace Fedora's builds with these. With `video-drivers-apple`
installed, the next `dnf upgrade` after it does so.

### Fedora Silverblue

On Silverblue (and the other Fedora Atomic desktops) packages are layered
with `rpm-ostree`, which cannot replace a package of the base image without
an override. `ffmpeg` replaces Fedora's `ffmpeg-free`, so instead of
overriding it, rebase onto this repository's image: Fedora Silverblue with
`ffmpeg` already swapped in and this repository enabled. Then layer the
drivers for your GPU on top as usual:

The image is signed with the same key as the packages. Before the first
rebase, install `rpmfission-image-trust` from the repository: it makes the
system accept the image only with a valid signature by that key, and tells it
where the signatures are published. Reboot so that the policy is in effect,
then rebase with `ostree-image-signed`, which refuses an unsigned or tampered
image:

```sh
sudo curl -fsSL https://martinrixham.github.io/rpmfission/rpmfission.repo -o /etc/yum.repos.d/rpmfission.repo
rpm-ostree install rpmfission-image-trust
systemctl reboot
rpm-ostree rebase ostree-image-signed:docker://ghcr.io/martinrixham/rpmfission-silverblue:45
systemctl reboot
rpm-ostree uninstall rpmfission-image-trust    # the image has it now
rpm-ostree install video-drivers-amd    # or video-drivers-intel, video-drivers-nvidia
```

rpm-ostree checks `rpmfission-image-trust` against the repository's key, as
it does every package from it. The image holds the package, so
`rpm-ostree upgrade` keeps checking the signature. If you rebased with
`ostree-unverified-registry` before the image was signed, `rpm-ostree upgrade`
and reboot to get an image that holds it, then rebase again with
`ostree-image-signed:docker://`.

Use `:44` for Fedora 44. `rpm-ostree upgrade` then follows the image, which
is rebuilt every night from Fedora's and whenever `ffmpeg` or a driver is
published here. `mesa-va-drivers-freeworld` must match Fedora's mesa exactly,
so a new image is only pushed once the drivers can be layered on it: when
Fedora updates mesa, the image waits for the `mesa-freeworld` rebuild, and
upgrades keep working meanwhile on the last image. Other packages of this
repository install with `rpm-ostree install` on Fedora's own images too.

The image is x86_64 only. Fedora Asahi Remix has no Atomic edition, and its
packages here (`video-drivers-apple`, `mesa`, `gstreamer1-plugins-bad-free`
and `fairydust-kernel`) replace Fedora's or run bootloader scriptlets, which
rpm-ostree does not allow.

### Zellij in a container

The `zellij` package has only the `zellij` command, which runs on the host, and
its shell completions.
`zellij-toolbox` adds a command of that name, which runs zellij in a Toolbx
container, so its panes are shells in the container:

```sh
sudo dnf install zellij-toolbox
```

It also has the desktop entry, which runs `zellij-toolbox`, and the system-wide
config, `/etc/zellij/config.kdl`.

The first start creates the container, also called `zellij-toolbox`, with
`toolbox create` from the latest `fedora-toolbox` image, which takes a
download. It shares what Toolbx containers share, such as the home directory,
`/tmp` and the network, and the rest of the host is at `/run/host`. It has the
host's prompt, with `fedora` as the host, and `sudo dnf install` in it needs no
password and has this repository enabled. A shell in it without zellij:

```sh
toolbox enter zellij-toolbox
```

Containers created before 0.46.1-7 are not Toolbx's, so `toolbox enter` cannot
use them; `zellij-toolbox` still does, and says how to replace them.

zellij is installed in the container, so upgrade it there, with
`sudo dnf upgrade zellij`, rather than on the host. Each start copies the
host's `/etc/zellij/config.kdl` to the container.

`podman` in the container is a client of the host's, through `CONTAINER_HOST`
and the user's `podman.socket`, which the first start enables. It is also
podman's connection `local`, which `podman-tui` needs. Paths in `-v` are the
host's.

`systemctl`, `journalctl`, `systemd-run` and the like in the container are
clients of the host's systemd. Use them without `sudo`, as the container's root
is not the host's; what needs privileges asks for the host's password. Units in
`~/.config/systemd/user` are shared, but paths in units are the host's.
`journalctl` shows only the user's own messages, as the host's groups do not
reach the container. For the system's, run it on the host:

```sh
systemd-run --user --quiet --wait --pipe journalctl -b --no-pager
```

`flatpak` in the container runs the host's, so `flatpak update` updates the
host's apps. Use it without `sudo` too. Paths given to it are the host's. If
`flatpak` is installed in the container, that is used instead.

The container keeps its Fedora release and what is installed in it. To replace
it with a new one, which ends the sessions running in it:

```sh
podman rm -f zellij-toolbox
```

Run by root, or in a container, `zellij-toolbox` runs zellij directly, which
needs the `zellij` package there.

#### As a Flatpak

`zellij-toolbox` is also a Flatpak, for x86_64 and aarch64, which needs nothing
layered on Silverblue:

```sh
flatpak install https://martinrixham.github.io/rpmfission/zellij-toolbox.flatpakref
```

It has foot and the font, and needs toolbox and podman on the host, and a
Wayland session.
Its runtime comes from Flathub. It uses the same container as the package, so
either one opens the same sessions, and both can be installed. It has the same
system-wide config, which the host's `/etc/zellij/config.kdl` overrides. It also
has a copy of Fedora's prompt (`bash-color-prompt`), which the container gets if
the host does not have it. Its launcher and window are called
Zellij, and its entry in software centres Zellij Toolbox.

It is not sandboxed: it runs podman on the host, through which it can do
anything you can. Flatpak is only how it is delivered.

### DisplayPort over USB-C on Apple Silicon

`fairydust-kernel` swaps Fedora Asahi Remix's 16K kernel (`kernel-16k`) for
the same kernel with the patches of Asahi's `fairydust` branch, which give
the front-left USB-C port of the MacBook Air 13" and 15" (M2) and MacBook Pro
13" (M2) DisplayPort output, with audio and hotplug. No other port carries
video. The patches are Asahi's work in progress, by their own account hacks,
and the port's power domain stays on, which costs some battery life at idle.
m1n1, the bootloader stage that hands the device tree to the kernel, stays
Fedora's: it reserves the firmware of the display coprocessor the port uses
on M2 Macs from 1.9.9, the version Fedora ships, at least.

```sh
sudo dnf install fairydust-kernel
```

This installs the fairydust kernel as `fairydust-kernel-16k`, beside
Asahi's `kernel-16k`, which keeps coming from Asahi. It becomes the default
boot entry, and `/boot/efi/m1n1/boot.bin`, m1n1 stage 2, is rebuilt with its
device trees. It stays the default when Asahi's kernel is updated:
`fairydust-kernel` sets it back after every transaction that installs a
kernel. Reboot to start it; `uname -r` then ends in
`.fairydust.fc44.aarch64+16k`. To swap back:

```sh
sudo dnf remove fairydust-kernel
```

This makes Asahi's newest 16K kernel the default again and rebuilds
`boot.bin` with its device trees. dnf also removes the `fairydust-kernel-16k`
packages it installed with it. If it keeps the running kernel, reboot into
Asahi's and run `sudo dnf autoremove`.

m1n1 runs before GRUB, so a broken `boot.bin` can only be fixed from macOS
recovery: keep a copy of it first. For the same reason, picking the other
kind of kernel in GRUB boots it with the default kernel's device trees.

The fairydust kernel must be rebuilt for each Asahi kernel. A build older
than Asahi's newest is not published (see
`fairydust-kernel/tests/30-newer-than-asahi.sh`); see the top of
`fairydust-kernel/fairydust-kernel.spec` for the update. The debug kernel,
debuginfo, `kernel-headers` and the tools are not built, and Asahi's stay in
use.

`mesa-va-drivers-freeworld` replaces the shared `libgallium` of Fedora's Mesa,
so it must be exactly the version of Fedora's `mesa-dri-drivers`. Until it is
rebuilt for a Fedora Mesa update, dnf holds that update back.

### Speech recognition

`whisper` is whisper.cpp built with its Vulkan backend, so it runs Whisper
models on the GPU wherever there is a Vulkan driver, including on Apple
Silicon under Fedora Asahi Remix, and on the CPU otherwise. Models are not
packaged; download one into the current directory and transcribe a WAV,
MP3, FLAC or Ogg Vorbis file:

```sh
sudo dnf install whisper
whisper-download-ggml-model medium.en-q5_0
whisper-cli -m ggml-medium.en-q5_0.bin -f talk.mp3
```

On an M2 MacBook Air, the GPU transcribes with `medium.en-q5_0` about 3.6
times as fast as the CPU; with `base.en` and `small.en`, whose time goes
mostly into decoding, it gains little. Its libraries are private, in
`/usr/lib64/whisper`, so it installs alongside Fedora's `whisper-cpp`;
`whisper-devel` builds against them (see the top of its spec).

`python3-pywhispercpp`, the Python bindings for whisper.cpp, here replaces
Fedora's, a CPU-only build with its own copy of whisper.cpp, with one built
against `whisper`, so programs that use it run on the GPU too. dnf does not
replace a package with one from another vendor on upgrade, so if Fedora's is
already installed, as `ibus-speech-to-text` installs it, swap it by hand:

```sh
sudo rpm -e --nodeps python3-pywhispercpp
sudo dnf install python3-pywhispercpp
```

`tuxtalk` is a dictation app: hold F8, speak, and the text is typed at
the cursor. It runs NVIDIA's Parakeet as well as Whisper models, and corrects
and formats what was said:

```sh
sudo dnf install tuxtalk
```

Its first start downloads a model and offers to set up its hotkey helper, a
system service that reads the keyboard, so that no `input` group is needed.
Removing the package removes the helper.

Upstream's own packages are for x86_64 only, and run models on the processor
with libraries Fedora does not package. This build has TuxTalk's patched
whisper.cpp in `/usr/lib64/tuxtalk` and runs every model on it, on the GPU
through Vulkan, Apple Silicon's included, or on the processor. CUDA is left
out, so NVIDIA cards use Vulkan too. The optional AI corrections still
download llama.cpp's own build of its server when they are turned on.

A new version of TuxTalk can move to another whisper.cpp, which the build
checks: set `whisper_cpp_version` in its spec to match.

### Language Server Client

`language-server-client` is a code editor, whose command is `lsc`:

```sh
sudo dnf install language-server-client
```

It comes with the language servers that Fedora does not have: TypeScript's,
Pyright, bash-language-server, and Visual Studio Code's for JSON, CSS and SCSS.
These, and Tree-sitter's grammars, are not built from source, but are the files
their own projects publish, at the versions and checksums upstream pins. They run
on Fedora's Node.js, but for TypeScript's, which is a program.

For C, C++ and Rust it uses Fedora's `clang-tools-extra` and `rust-analyzer`, and
`ShellCheck` for shell scripts, which dnf installs with it by default. For Go,
install `gopls`.

#### As a Flatpak

It is also a Flatpak, for x86_64 and aarch64:

```sh
flatpak install https://martinrixham.github.io/rpmfission/language-server-client.flatpakref
```

It has all the servers that upstream includes, and Node.js: on aarch64 that is all
but `clangd`, which it takes from the host, as it does `gopls`. Rust needs Cargo on
the host.

It is not sandboxed: it runs the servers on the host, where the compilers and
packages are that your code needs, for which it has permission to run any command
there.

### MDHero as a Flatpak

`mdhero` is also a Flatpak, for x86_64 and aarch64:

```sh
flatpak install https://martinrixham.github.io/rpmfission/mdhero.flatpakref
```

It can read and write your files, as the package can: through the file
chooser's portal alone it would not get a document's images, the documents it
links to, or changes made by other editors. Flatpak keeps the system's own
directories and `/tmp` from it. Its settings are its own, in
`~/.var/app/com.mdhero.app`.

### Gmail for `mailto:` links as a Flatpak

`gmail-mailto` is also a Flatpak, for x86_64 and aarch64:

```sh
flatpak install https://martinrixham.github.io/rpmfission/gmail-mailto.flatpakref
```

To make it the default, choose Gmail under Settings, Apps, Default Apps, Mail,
or run:

```sh
xdg-mime default io.github.martinrixham.GmailMailto.desktop x-scheme-handler/mailto
```

It is sandboxed, with no permissions: it opens Gmail in the default browser
through the desktop's portal. With the package installed too, Gmail is listed
twice.

## Layout

The layout follows COPR's conventions so that packages can be moved to COPR
without changes:

- `<name>/<name>.spec`: one directory per package, with the spec and any local
  sources or patches.
- `<name>/sources`: SHA512 checksums of the spec's downloaded sources, in
  dist-git format (`sha512sum --tag <file>`). Every remote source must be
  listed, and the SRPM build fails on a missing or mismatched checksum.
- `# rpmfission-fedora: <op> <release>`: optional spec comments (`op` one of
  `<`, `<=`, `>`, `>=` and `=`) that limit the Fedora releases the package
  builds for, such as `< 45`. A package can so have a spec per range of
  releases, as `ffmpeg` and `ffmpeg8` do. A malformed line fails the build.
- `# rpmfission-waits-for-fedora: <package>`: an optional spec comment that
  leaves the package out of a Fedora release whose stable repositories have an
  older version of that Fedora package than the spec's. The build already
  published for the release stays until Fedora catches up.
- `<name>/sources.sh`: an optional hook that generates sources that cannot be
  downloaded, such as vendored Rust crates, Go modules or node_modules. It runs in a
  directory that already holds the spec's downloaded sources.
- `# rpmfission-srpm-requires: <package>...`: spec comments naming the
  packages the hook needs, such as `cargo`, `git-core` or `pnpm`. Only
  `rpmdevtools` and `rpm-build` are installed for every package; the SRPM
  build installs these as well, where they are missing. A malformed line fails
  the build.
- `<name>/flatpak/<app>.yml`: an optional Flatpak manifest, on the `stable`
  branch, with the app's `<app>.metainfo.xml` and a `test.sh` that is given the
  built bundle. It is published as `<name>.flatpakref`, so a package can have
  one.
- `.copr/Makefile`: the entry point for COPR's **make_srpm** source method.
  It calls `.copr/srpm.sh`, which installs the spec's
  `rpmfission-srpm-requires`, downloads sources with `spectool`, checks them
  against `sources`, runs the hook and builds the SRPM.

CI does what COPR does: it builds the SRPM through `.copr/Makefile`, then
rebuilds it with `mock` in the `fedora-<release>-<arch>` chroot, on a GitHub
runner of that architecture (`ubuntu-24.04-arm` for aarch64). A package whose
`ExclusiveArch` or `ExcludeArch` rules out an architecture is not built
for it, nor is a package for a release its `rpmfission-fedora` lines rule
out, or that its `rpmfission-waits-for-fedora` line waits for. The network is
off during the RPM build. The published repository uses COPR's per-chroot
layout (`fedora-$releasever-$basearch/`).

## Building locally

```sh
make -f .copr/Makefile srpm outdir=out spec=zellij/zellij.spec
mock -r fedora-45-x86_64 --rebuild out/*.src.rpm
```

Use `fedora-45-aarch64` on an aarch64 machine, and `fedora-44-*` for Fedora
44. mock can build it on x86_64
through `qemu-user-static`, but slowly.

## CI

- A push to `main` builds the packages whose directories changed. A change
  under `.copr/` or `.github/` rebuilds everything.
- Running the workflow by hand builds the listed packages, or `all`.
- A package whose spec has a `BuildRequires` on another package of this
  repository (`<pkg>`, `<pkg>-devel`, `<pkg>-libs` or `<pkg>-static`, such as
  ffmpeg's on `x264-devel`) builds in a second stage. Its mock chroot gets the
  RPMs built in the first stage and the published repository. Name such
  dependencies as packages, not `pkgconfig()`, so that the build is staged.
  The dependencies themselves must not need this repository.
- Every package is built for each Fedora release in `FEDORA_RELEASES` at the
  top of `.github/workflows/build.yml`. A release whose chroot is not yet on
  `gh-pages` gets every package. Add a release when it branches or ships, and
  remove it at end of life. Its chroot is then deleted from `gh-pages`, and
  its release, on the next publish.
- Built binary RPMs are uploaded to a GitHub release per chroot, tagged with
  the chroot's name, such as `fedora-45-x86_64`. The two newest builds of each
  package are kept. The repository metadata, `.repo` file and key are on the
  `gh-pages` branch, force-pushed as a single commit, and the metadata points
  dnf at the release assets: GitHub Pages times out deploying the RPMs
  themselves. SRPMs and debuginfo packages are kept only as workflow
  artifacts, along with the mock logs.
- The metadata includes an AppStream catalogue, from which GNOME Software
  lists applications (see `.github/scripts/appstream.sh`). An application is
  in it if its package ships a metainfo file in `/usr/share/metainfo` whose
  `launchable` names its desktop file.

- Only `main` publishes. Builds of other branches keep their RPMs as
  workflow artifacts.
- A run publishes its RPMs, Flatpaks and image signatures in one job, after
  everything has built, with a single push to `gh-pages`
  (`.github/scripts/push-site.sh`), as every push starts a GitHub Pages
  deployment. A part that fails is left out of the push.
- Every build is tested after both build stages, in a container of the
  chroot's release, on a runner of its architecture (see
  `.github/scripts/run-tests.sh`). The tests are the executable files in the
  top-level `tests/` directory, run for every package, then those in the
  package's own `tests/` directory. A change to the top-level `tests/` builds
  nothing; it is first run by the next build of each package. Tests get the run's RPMs for the chroot as a dnf
  repository ahead of the published one. A package whose tests do not all
  pass is not published for that chroot. A package leaves out a top-level test
  by naming it in its own `tests/skip-common`, with a comment saying why.
  To run them locally, give the script a directory of the run's RPMs and one
  of the package's own, as root in a Fedora container:
  `podman run --rm -v $PWD:/r -v ./rpms:/rpms -w /r fedora:44 .github/scripts/run-tests.sh ffmpeg8 fedora-44-aarch64 /rpms/run /rpms/ffmpeg8`.
  Add `-e REPO_URL=https://martinrixham.github.io/rpmfission` to test the
  upgrade from the published build.
  The common tests check that every dependency of the package can be met
  (`dnf repoclosure`), and that it upgrades from the published build,
  installs and removes with no scriptlet failing. `ffmpeg` and `ffmpeg8`
  check that their libraries provide every soname and symbol version of
  Fedora's `-free` libraries, and that `dnf swap ffmpeg-free ffmpeg
  --allowerasing` removes nothing else and leaves Fedora's GStreamer libav
  plugin decoding H.264 and H.265 through them.
  `fairydust-kernel` checks the device trees for DisplayPort over USB-C, the modules and
  the USB-C driver's hotplug patch, that it is at least as new as Asahi's kernel,
  boots it in QEMU with 16K pages, and installs and removes it beside Asahi's
  kernel to check the swap of the default boot entry and m1n1's device trees.
  They cannot test the hardware.
- The Silverblue image (`silverblue/`, built by
  `.github/workflows/build-image.yml`) is rebuilt for each release in
  `FEDORA_RELEASES`, on x86_64: every night by the update workflow, with a
  build of a package that `silverblue/rebuild-packages` lists, and on a change
  to `silverblue/`. In a build it gets the run's tested RPMs ahead of the
  published ones, from a repository on localhost (`RUN_REPO`). `silverblue/test.sh`
  checks that `ffmpeg` replaced Fedora's and that the `video-drivers-*`
  packages install with every package of the image locked at its version, as
  rpm-ostree layers them. Only `main` pushes, and only an image that passed,
  as `ghcr.io/<owner>/<repo>-silverblue:<release>-candidate`. The build's publish
  job, or at night a job of its own, (`.github/scripts/sign-image.sh`) signs it with the RPM signing key, puts
  the signature on `gh-pages` under `sigstore/` (ghcr.io cannot store GPG
  signatures), waits for GitHub Pages to serve it, then moves `<release>` to
  the image with a pull that the signature policy must accept. The two
  jobs share a concurrency group, as both rewrite `gh-pages`. To build and test it
  locally:
  `podman build --build-arg FEDORA_RELEASE=45 -t silverblue silverblue && podman run --rm -v ./silverblue/test.sh:/test.sh:ro,z silverblue /test.sh`.
- A package's Flatpak (`<name>/flatpak/`, built by
  `.github/workflows/flatpak.yml`) is built when the package's directory
  changes. `zellij-toolbox`, `mdhero`, `gmail-mailto` and `language-server-client`
  have one.
  `zellij-toolbox/flatpak/test.sh` installs it and runs its launcher on a terminal with
  podman stubbed, checking that resizes reach podman, which `flatpak-spawn` does
  not pass on itself. It cannot test foot's window. `mdhero/flatpak/test.sh` opens
  documents in the app on a virtual display. `gmail-mailto/flatpak/test.sh`
  opens a `mailto:` link with the portal stubbed, checking the link that reaches
  it. `language-server-client/flatpak/test.sh` runs each language server from the
  sandbox and opens the window on a virtual display. Only `main` publishes
  (`.github/scripts/publish-flatpak.sh`), to a Flatpak repository in `flatpak/`
  on `gh-pages`, signed with the RPM signing key. Only the newest build is kept, and an app
  whose manifest is gone is removed.

## Upstream updates

A daily workflow (`.github/workflows/update.yml`, with its scripts in
`update/`) checks the upstream GitHub
repository of each package, the first `github.com/<owner>/<repo>` in the
spec's `URL` or `Source` fields. When the latest release (not a draft or
pre-release) is newer than the spec's `Version`, it keeps an issue titled
`<name>: newer version available` open, with a checklist for the update, and
the workflow run fails. The issue closes itself once the spec is up to date.
Packages with no GitHub releases,
such as tui-torrent, are skipped, as are those hosted elsewhere: ffmpeg,
ffmpeg8, x264 and x265 are updated by hand. mozilla-vpn also needs three of upstream's git submodules,
which the tag's tarball leaves out: a bump updates the commits at the top of
its spec to those the new tag pins (`sources.sh` fails until they match),
along with their checksums, and its `nftables_version` to that of
`linux/netfilter/go.mod`: the netfilter library builds against Fedora's Go
packages, but for nftables, which Fedora does not package. Keep x264 and x265 at RPM Fusion's sonames
while their packages, which link them, are installed alongside.

The Zellij Flatpak's versions of foot, its libraries, the font, Fedora's prompt and the
runtime, in `zellij-toolbox/flatpak/`, and zellij's logo, in `zellij-toolbox/`, are
not checked, and are updated by hand.

MDHero's Flatpak, in `mdhero/flatpak/`, is updated with its spec: the
version and checksum of its source are in the manifest too, and the version in
the metainfo. Its crates and npm packages are those of MDHero's lockfiles.
After a change of version, unpack MDHero's source and run:

```sh
mdhero/flatpak/deps.py <MDHero source>
```

The manifest's pnpm, and its Node.js, are not checked, and are updated by hand.

gmail-mailto's Flatpak, in `gmail-mailto/flatpak/`, is built from the package's own
files. The version in its metainfo is updated with its spec.

language-server-client comes with Prakriti, a git submodule of lsc's:
`prakriti_version` in its spec follows lsc's, and `sources.sh` fails until it does.
Its Flatpak, in `language-server-client/flatpak/`, is updated with its spec: the
versions and checksums of both are in the manifest too, and lsc's version in the
metainfo, which the package uses as well. After a change of version, unpack lsc's
source and run:

```sh
language-server-client/flatpak/deps.py <lsc source>
```

Keep the Flatpaks' runtimes aligned, so that installing several costs little
extra disk space: either use the same runtime and version, or runtimes built on
the same Freedesktop release, whose identical files OSTree stores only once.
MDHero's and language-server-client's GNOME 51, and Zellij's and gmail-mailto's
Freedesktop 26.08, are aligned in the second way, so move them together.

A spec that carries Fedora's patches for a package names it on a
`# rpmfission-fedora-patches: <package>` line. The same workflow compares the
spec's patches, by file name, with those of Fedora's spec for each release the
spec builds for, and keeps an issue open for each that differs, such as when
Fedora backports a fix, failing the workflow run meanwhile. Fedora patches
left out on purpose go on `# rpmfission-fedora-patches-ignore:` lines, with a
comment saying why. ffmpeg and ffmpeg8 do this.

A spec with a `# rpmfission-follows-fedora: <package>` line follows that Fedora
package instead: the issue comes when the oldest release in `FEDORA_RELEASES`
gets a new version of it. `mesa-freeworld` follows `mesa-dri-drivers` this
way, and `gstreamer1-plugins-bad-free` and `mesa` follow Fedora's own
packages. To update one, take Fedora's new spec and redo the changes the spec
marks.

A `# rpmfission-follows-asahi: <package>` line does the same for a package in
Asahi's `@asahi/kernel` COPR. `avd-fw-freeworld` follows `avd-fw` this way. To
update it, take the version and patches from Asahi's new source package.

With `release` after the package name, on either line, a new release of the
same version counts as an update too. `fairydust-kernel` follows
`kernel-16k-core` this way, as its release is Asahi's with a suffix.

Fedora's releases do not all get an update on the same day. A spec that needs
Fedora's packages at its own version, such as `gstreamer1-plugins-bad-free`,
has a `# rpmfission-waits-for-fedora: <package>` line, and is not built for a
release that is behind. Once that release has caught up, the same workflow
runs the **Build RPMs** workflow for the package. Only if that fails does it
keep an issue titled `<name>: rebuild failed` open, and fail the run, until the
build is published; it does not retry the same commit.

The same workflow also runs `dnf repoclosure` on the newest published build of
each package, for every chroot, against Fedora's `fedora`, `updates` and
`fedora-cisco-openh264` repositories. A dependency can break with no change
here: Fedora updates a library to a new soname (openapv 1.1 for ffmpeg), or
updates a package that one of ours requires at an exact version (mesa for
mesa-freeworld). It keeps an issue titled
`<package>: published RPMs have unmet dependencies` open for each source
package affected, listing what is missing per chroot, and fails the run
meanwhile. Usually a rebuild (bump `Release`) or an update to Fedora's new
version fixes it.

## Repository settings

- GitHub Pages must deploy from the `gh-pages` branch.
- The `rpmfission-silverblue` package on ghcr.io must be public, so that
  systems can pull it without logging in.
