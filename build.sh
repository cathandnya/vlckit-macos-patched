#!/bin/sh
#
# Build VLCKit (macOS) from source with the patches in patches/.
#
# This runs VLCKit's own build (buildVLCKit.sh) after copying patches/ into
# VLCKit's libvlc/patches/. The file names start with 9001- so that they are
# applied after VLCKit's own patches (0001-...).
#
# It builds libVLC and all of its contribs, which takes about 15 minutes on an
# Apple silicon Mac for the first time and uses about 10 GB in $WORK_DIR.
#
# The result is build/VLCKit.xcframework.zip. Upload it to a release and put
# its checksum in Package.swift.

set -eu

# VLCKit tag to build
VERSION=3.7.3
REPO=https://code.videolan.org/videolan/VLCKit.git

cd "$(dirname "$0")"
ROOT_DIR=$(pwd)
WORK_DIR=${WORK_DIR:-$ROOT_DIR/build}

if [ ! -d "$WORK_DIR/VLCKit" ]; then
    mkdir -p "$WORK_DIR"
    git clone --depth 1 --branch "$VERSION" "$REPO" "$WORK_DIR/VLCKit"
fi
cp patches/*.patch "$WORK_DIR/VLCKit/libvlc/patches/"
# VLCKit.xcodeproj targets macOS 10.9, which current Xcode no longer accepts
# (the minimum is 12.0).
sed -i '' 's/MACOSX_DEPLOYMENT_TARGET = 10\.[0-9]*;/MACOSX_DEPLOYMENT_TARGET = 12.0;/' \
    "$WORK_DIR/VLCKit/VLCKit.xcodeproj/project.pbxproj"
# pipe2() and dup3() are declared in the macOS 27 SDK and are available only on
# macOS 27 and later. Without this, libVLC's configure finds pipe2, vlc_pipe()
# calls it through a weak import, and the app crashes by jumping to address 0
# on macOS 26 and earlier when it starts playback. VLCKit's build script turns
# off functions newer than the minimum OS with ac_cv_func_*=no, but its list
# does not have these yet. Editing the script also makes it reconfigure libVLC.
if ! grep -q 'ac_cv_func_pipe2=no' "$WORK_DIR/VLCKit/buildMobileVLCKit.sh"; then
    sed -i '' 's/^\( *\)export ac_cv_func_timespec_get=no$/&\
\
\1# Added symbols in macOS 27 \/ iOS 27 (added by vlckit-macos-patched)\
\1export ac_cv_func_pipe2=no\
\1export ac_cv_func_dup3=no/' "$WORK_DIR/VLCKit/buildMobileVLCKit.sh"
    grep -q 'ac_cv_func_pipe2=no' "$WORK_DIR/VLCKit/buildMobileVLCKit.sh"
fi

# libVLC's build downloads each source from the VideoLAN mirror with
# "curl -f -L --retry 3" and falls back to the original site if that fails.
# The mirror does not have some of them (yasm 1.3.0 and meson 0.63.0 as of
# 2026-12-23), and the curl 8.14.1 in /usr/bin of macOS 27.3 exits with 0 for
# a 404 when both -f and --retry are given, so the fallback never runs and the
# build stops at the checksum check. With --retry-all-errors it exits with 22
# again. VLC's build scripts put $VLC_PATH before /usr/bin in PATH.
curl_wrapper_dir="$WORK_DIR/curl-wrapper"
mkdir -p "$curl_wrapper_dir"
cat > "$curl_wrapper_dir/curl" <<'EOF'
#!/bin/sh
exec /usr/bin/curl --retry-all-errors "$@"
EOF
chmod +x "$curl_wrapper_dir/curl"
export VLC_PATH="$curl_wrapper_dir${VLC_PATH:+:$VLC_PATH}"

(cd "$WORK_DIR/VLCKit" && ./buildVLCKit.sh)

# Fail if the framework still imports functions that are missing on older
# macOS versions (see above).
binary="$WORK_DIR/VLCKit/build/VLCKit.xcframework/macos-arm64_x86_64/VLCKit.framework/Versions/A/VLCKit"
for arch in arm64 x86_64; do
    if dyld_info -arch "$arch" -imports "$binary" | grep -E ' _(pipe2|dup3)( |$)'; then
        echo "error: $arch still imports functions that need macOS 27" >&2
        exit 1
    fi
done

archive="$WORK_DIR/VLCKit.xcframework.zip"
rm -f "$archive"
(cd "$WORK_DIR/VLCKit/build" && ditto -c -k --keepParent VLCKit.xcframework "$archive")
echo "archive:  $archive"
echo "checksum: $(swift package compute-checksum "$archive")"
