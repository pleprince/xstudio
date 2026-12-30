# xSTUDIO FFmpeg 9.1 Upgrade Plan

## Scope

Upgrade xSTUDIO's FFmpeg dependency to 9.1, with the following additional
requirements:

- Include the OpenAPV codec (`liboapv` encoder).
- Include the `zscale` filter (`zimg`).
- Include the `ocio` filter (`OpenColorIO`).

Exception agreed: vcpkg overlay-port changes under
`cmake/vcpkg_overlay_ports/` are permitted for `liboapv`, `zimg` and
OpenColorIO support. xSTUDIO's CMake files, `FindFFMPEG.cmake`, CI scripts,
triplets, and existing build scripts are not changed.

## Current State / Findings

- The tree currently pins `ffmpeg` to `8.1.2#3` in `vcpkg.json` (not 7.1; commit
  `91af4113` already moved `7.1.1#2 -> 8.1.2#3`). Documentation still lists
  `7.1.x - 8.1.x`.
- The existing `builtin-baseline` (`9fa95bf687fa6ae7f2da0673a8067e5fc1515c27`)
  already contains the vcpkg ffmpeg port at version `9.1#2`.
- All ffmpeg features currently requested by xSTUDIO exist in `9.1#2`.
  `openssl` transitively enables `network` and `version3`; HTTPS/SFTP support is
  preserved. No baseline bump is required.
- The vcpkg ffmpeg `9.1#2` port has no features for OpenAPV, zimg or
  OpenColorIO. All three require extending a local overlay copy of the ffmpeg
  port.
- `zimg` exists in the pinned baseline at `3.0.6` (satisfies FFmpeg's
  `zimg >= 2.7.0` check). No new overlay port is required for zimg.
- `opencolorio` already exists in xSTUDIO's manifest, pinned to `2.5.1#0` via
  override (baseline is `2.6.0`). No new overlay port is required for OCIO.
- `openapv` does not exist in vcpkg baseline or master; use a local overlay port
  for OpenAPV `v1.1.4.0` (BSD-3-Clause). Local validation confirmed OpenAPV
  v1.1.4.0 builds and FFmpeg n9.1's `liboapvenc.c` compiles against its headers.
- FFmpeg 9.1 has a native `apv` decoder enabled by default. OpenAPV adds the
  external `liboapv` encoder (`-c:v liboapv`); FFmpeg has no liboapv decoder
  wrapper.
- Source/API audit against FFmpeg 9.1 (`libavcodec`/`libavformat` major 63,
  `libavutil` major 61):
  - All types, fields and functions used by xSTUDIO's FFmpeg media reader,
    VideoToolbox backend and ffprobe plugin exist in 9.1.
  - Existing version guards select the modern channel-layout API.
  - Legacy `FF_API_LAVF_AVCTX` / `FF_API_PRIVATE_OPT` branches are inactive.
  - The only deprecated API still called is `av_init_packet()` in
    `ffmpeg_decoder.cpp`; it still compiles on 9.1 (`FF_API_INIT_PACKET` is
    enabled until major 64) but is redundant after `av_packet_alloc()`.
- FFmpeg 9.1 CLI compatibility was checked locally: the `colorspace` filter
  expression, thumbnail command, `-pixel_format`, `libx264`, `prores_ks`,
  VideoToolbox encoding, `aac_at`, `zscale`, and `ocio` filter compilation all
  work.
- Existing test caveat: `src/plugin/media_metadata/ffprobe/test/ffprobe_test.cpp`
  has a stale fixture (`/u/al/dev/...`, fields behind removed `FF_API_*`
  macros). It is already stale relative to modern FFmpeg and should not gate
  this upgrade unless separately refreshed.

## Minimal Change Set

### 1. `vcpkg.json` (root manifest)

- Change the ffmpeg override from `"8.1.2#3"` to `"9.1#2"`.
- Add these features to the ffmpeg dependency feature list:
  - `"openapv"`
  - `"zscale"`
  - `"ocio"`
- Keep `builtin-baseline`, the OpenColorIO `2.5.1#0` override, and all other
  dependencies/features unchanged.

### 2. Add `cmake/vcpkg_overlay_ports/openapv/`

Create a local vcpkg port for OpenAPV `v1.1.4.0`:

- `vcpkg.json`
  - name `openapv`
  - version `1.1.4.0`
  - license `BSD-3-Clause`
  - `supports: "!x86"` (xSTUDIO targets x64/arm64)
  - dependencies: `vcpkg-cmake`, `vcpkg-cmake-config`, and `pthreads` on Windows
- `portfile.cmake`
  - fetch `AcademySoftwareFoundation/openapv`, tag `v1.1.4.0`
  - build the library only (`OAPV_BUILD_APPS=OFF`, tests off)
  - honor `VCPKG_LIBRARY_LINKAGE` for static vs shared
  - install headers under `include/oapv`, libraries, `oapv.pc`, copyright
- Small patches:
  - allow MSVC configuration instead of upstream's `"Not supported yet!"`
    branch and provide the needed compile definitions/flags
  - install the MSVC import library into `lib/` rather than `lib/import`
  - generate/install `oapv.pc` on MSVC as well (FFmpeg's configure discovers
    liboapv strictly via `pkg-config`: `oapv >= 0.2.0.0`)

### 3. Add `cmake/vcpkg_overlay_ports/ffmpeg/`

Copy the baseline ffmpeg `9.1#2` port files into the existing overlay-port
layout (same pattern as `opentimelineio`). Keep version `9.1` and port-version
`2` so it matches the manifest override.

In the overlay `vcpkg.json`:

- Add feature `openapv` depending on `openapv`.
- Add feature `zscale` depending on `zimg`.
- Add feature `ocio` depending on `opencolorio`.

In the overlay `portfile.cmake`, add feature switches:

- `openapv` selected: `--enable-liboapv`; otherwise `--disable-liboapv`
- `zscale` selected: `--enable-libzimg`; otherwise `--disable-libzimg`
- `ocio` selected: `--enable-libopencolorio`; otherwise
  `--disable-libopencolorio`

FFmpeg's configure automatically enables `CONFIG_ZSCALE_FILTER` and
`CONFIG_OCIO_FILTER` when the libraries are enabled; no explicit
`--enable-filter` flags are needed.

### 4. Source cleanup

`src/plugin/media_reader/ffmpeg/src/ffmpeg_decoder.cpp`:

- Remove the redundant deprecated `av_init_packet(newPacket);` call in
  `FFMpegDecoder::first_frame_timecode()`. `av_packet_alloc()` already returns
  an initialized packet.
- No other source/reader/renderer changes are required. Users can select
  `-c:v liboapv`, `-vf zscale`, and `-vf ocio` through existing FFmpeg CLI
  options/custom presets.

### 5. Documentation

`docs/reference/build_guides/dependencies.rst`:

- Update ffmpeg compatibility range from `7.1.x - 8.1.x` to `7.1.x - 9.1.x`.
- Leave old distro-specific FFmpeg 5.1 build guides untouched.

## Validation Steps

### Step 1: Dependency resolution and builds

- Run the existing dependency install scripts unchanged (`ci/*/scripts/build-deps.*`).
- Confirm resolved versions:
  - `ffmpeg 9.1#2`
  - `openapv 1.1.4.0`
  - `zimg 3.0.6`
  - `opencolorio 2.5.1#0`
- Confirm installed `libavcodec/version_major.h` shows `63` and
  `libavutil/ffversion.h` shows `9.1`.
- Confirm `pkg-config --modversion oapv` reports `1.1.4.0` on Linux, macOS and
  Windows; confirm `zimg` and `OpenColorIO` pkg-config modules resolve.
- FFmpeg configure log confirms liboapv, libzimg and OpenColorIO were found and
  enabled (no fallback to disabled).

### Step 2: FFmpeg capability checks

- Generated `config_components.h` contains:
  - `CONFIG_LIBOAPV_ENCODER 1`
  - `CONFIG_ZSCALE_FILTER 1`
  - `CONFIG_OCIO_FILTER 1`
- Built ffmpeg binary reports:
  - `ffmpeg -encoders | grep -i oapv` -> `liboapv`
  - `ffmpeg -decoders | grep -w apv` -> native `apv` decoder
  - `ffmpeg -filters | grep -E ' (zscale|ocio) '` -> both filters
  - `ffmpeg -h encoder=liboapv` lists `preset`, `qp`, `oapv-params` and
    10/12-bit 4:2:2/4:4:4 pixel formats.
- Verify bundled ffmpeg binary version is 9.1 and lists the same capabilities.

### Step 3: Source compile check

- Build all FFmpeg-consuming targets through the existing platform scripts:
  - `media_reader_ffmpeg`
  - `media_reader_ffmpeg_macos` (macOS)
  - `media_metadata_ffprobe`
  - `ffmpeg_test`
- Confirm zero compile/link errors and no remaining deprecated FFmpeg API calls
  in xSTUDIO source.
- Verify timecode extraction still works (covers removed `av_init_packet` call).

### Step 4: Runtime filter / codec smoke tests

Using the built/bundled ffmpeg binary:

- OpenAPV encode:
  `ffmpeg -f lavfi -i testsrc2=size=320x240:rate=24 -t 1 -pix_fmt yuv422p10le -c:v liboapv -qp 25 out.mov`
  - Verify with `ffprobe` and decode back with native `apv` decoder:
    `ffmpeg -i out.mov -f null -`
  - If possible, open the encoded APV file in xSTUDIO to exercise the media
    reader's native APV decode path.
- zscale:
  `ffmpeg -f lavfi -i testsrc2=size=320x240:rate=24 -t 1 -vf 'zscale=w=160:h=120' -f null -`
- ocio:
  Run an `ocio` filter chain using a minimal OCIO config or an existing
  `OCIO` environment config (`ocio=config=<path>:input=<in>:output=<out>`), and
  verify pixels/format.
- Re-run existing FFmpeg reader checks:
  - decode `test_resource/media/test.mov` at first/middle/last frames
  - audio/AV sync, attached pictures, image sequences, timecode streams,
    thumbnail generation
  - packed YUV fallback and DNxHR `.dneg.mov` range override
  - on macOS, VideoToolbox prefer/only/off and fallback paths
- Re-run existing video-output CLI checks:
  - H.264, ProRes, DNxHD presets
  - `colorspace=bt709:iall=bt601-6-625:fast=1`
  - filesystem-browser thumbnail command
  - `-timecode` and `-pixel_format`

### Step 5: Test suite and packaging

- Configure with `BUILD_TESTING=ON`; run `ffmpeg_tests` (pixel-format helpers,
  colourspace mapping, VideoToolbox tests when generated media exists).
- `ffprobe_test` is a known pre-existing stale fixture; skip or refresh it
  separately (capture actual 9.1 output if refreshing).
- Packaging validation on macOS/Windows/Linux:
  - confirm `liboapv`, `libzimg` and `libOpenColorIO` runtime libraries are
    deployed next to the bundled ffmpeg binary / app bundle where required
    (OpenColorIO is already an xSTUDIO dependency; `liboapv` and `zimg` are
    new transitive runtime deps of FFmpeg)
  - macOS: verify `xSTUDIO.app/Contents/MacOS/ffmpeg` runs after the existing
    rpath fixup and loads all dylibs
  - Windows: verify `ffmpeg.exe` and required DLLs are in the install `bin`
  - Linux: verify shared libraries load without missing symbols
- Confirm zero changes were made to xSTUDIO CMake/CI/triplet build scripts
  other than adding the overlay-port dependency configuration.

## Rollback

- Revert the `vcpkg.json` override/feature changes and remove the added
  overlay-port directories (`openapv` and the modified `ffmpeg` overlay), plus
  the one-line `av_init_packet` cleanup if desired.
- Clear stale `vcpkg_installed` / CMake cache state; vcpkg binary cache will
  rebuild the previous `8.1.2#3` package graph.
- No data or migration changes are involved.
