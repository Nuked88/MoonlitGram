#!/usr/bin/env bash
# Compila le dipendenze di Telegram Desktop che Debian 13 non fornisce (o
# fornisce troppo vecchie) e le installa in Libraries/linux (ignorata da git).
# Versioni e opzioni sono quelle del Dockerfile ufficiale
# (desktop/Telegram/build/docker/centos_env/Dockerfile).
#
# Uso: packaging/linux/build-deps.sh [--force]
#   --force  ricompila anche le dipendenze già installate
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PREFIX="$ROOT/Libraries/linux"
WORK="$ROOT/Libraries/linux-src"
JOBS="${JOBS:-$(nproc)}"
FORCE=0
[ "${1:-}" = "--force" ] && FORCE=1

mkdir -p "$PREFIX" "$WORK"
export CMAKE_PREFIX_PATH="$PREFIX"
export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig:$PREFIX/lib64/pkgconfig:${PKG_CONFIG_PATH:-}"
export CMAKE_BUILD_PARALLEL_LEVEL="$JOBS"
if command -v ccache >/dev/null; then
    export CMAKE_C_COMPILER_LAUNCHER=ccache CMAKE_CXX_COMPILER_LAUNCHER=ccache
fi

done_mark() { echo "$PREFIX/.done-$1"; }
need() {
    if [ "$FORCE" = 0 ] && [ -f "$(done_mark "$1")" ]; then
        echo "==> $1: già installata"
        return 1
    fi
    echo "==> $1"
}

# Clona un commit preciso in modo superficiale.
fetch() { # dir url ref
    rm -rf "$WORK/$1"
    git init -q "$WORK/$1"
    git -C "$WORK/$1" remote add origin "$2"
    git -C "$WORK/$1" fetch -q --depth=1 origin "$3"
    git -C "$WORK/$1" reset -q --hard FETCH_HEAD
}

cmake_install() { # dir [cmake args...]
    local d="$1"; shift
    cmake -S "$WORK/$d" -B "$WORK/$d/build" -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$PREFIX" \
        -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
        "$@"
    cmake --build "$WORK/$d/build"
    cmake --install "$WORK/$d/build"
}

if need ada; then
    fetch ada https://github.com/ada-url/ada.git v3.2.4
    cmake_install ada -DADA_TESTING=OFF -DADA_TOOLS=OFF -DADA_INCLUDE_URL_PATTERN=OFF \
        -DBUILD_SHARED_LIBS=OFF
    touch "$(done_mark ada)"
fi

if need rnnoise; then
    fetch rnnoise https://github.com/xiph/rnnoise.git v0.2
    (cd "$WORK/rnnoise" && ./autogen.sh >/dev/null &&
        ./configure -q --prefix="$PREFIX" --enable-static --disable-shared --with-pic \
            --disable-examples --disable-doc &&
        make -s -j"$JOBS" && make -s install)
    touch "$(done_mark rnnoise)"
fi

if need tde2e; then
    fetch tde2e https://github.com/tdlib/td.git 51743dfd01dff6179e2d8f7095729caa4e2222e9
    cmake_install tde2e -DTD_E2E_ONLY=ON
    touch "$(done_mark tde2e)"
fi

if need tg_owt; then
    fetch tg_owt https://github.com/desktop-app/tg_owt.git 5c5c71258777d0196dbb3a09cc37d2f56ead28ab
    git -C "$WORK/tg_owt" submodule update -q --init --recursive --depth=1
    # L'abseil di Debian è compilata con absl::string_view != std::string_view:
    # usiamo quella inclusa in tg_owt, come la build ufficiale.
    cmake_install tg_owt -DTG_OWT_DLOPEN_PIPEWIRE=ON -DBUILD_SHARED_LIBS=OFF \
        -DCMAKE_DISABLE_FIND_PACKAGE_absl=ON
    touch "$(done_mark tg_owt)"
fi

# Debian 13 ha protobuf 3.21 senza file CMake: ne generiamo uno minimo con i
# target usati da cld3 (protoc e libprotobuf-lite di sistema).
if need protobuf-config; then
    protoc_bin="$(command -v protoc)"
    lite_lib="$(pkg-config --variable=libdir protobuf-lite)/libprotobuf-lite.so"
    [ -x "$protoc_bin" ] && [ -f "$lite_lib" ] || {
        echo "Servono protobuf-compiler e libprotobuf-dev" >&2; exit 1; }
    mkdir -p "$PREFIX/lib/cmake/protobuf"
    cat > "$PREFIX/lib/cmake/protobuf/protobuf-config.cmake" <<EOC
# Generato da packaging/linux/build-deps.sh per il protobuf di sistema.
set(protobuf_VERSION "$(pkg-config --modversion protobuf-lite)")
if (NOT TARGET protobuf::protoc)
    add_executable(protobuf::protoc IMPORTED)
    set_target_properties(protobuf::protoc PROPERTIES IMPORTED_LOCATION "$protoc_bin")
endif()
if (NOT TARGET protobuf::libprotobuf-lite)
    add_library(protobuf::libprotobuf-lite SHARED IMPORTED)
    set_target_properties(protobuf::libprotobuf-lite PROPERTIES
        IMPORTED_LOCATION "$lite_lib"
        INTERFACE_INCLUDE_DIRECTORIES "$(pkg-config --variable=includedir protobuf-lite)")
endif()
EOC
    printf 'set(PACKAGE_VERSION "%s")\nset(PACKAGE_VERSION_COMPATIBLE TRUE)\n' \
        "$(pkg-config --modversion protobuf-lite)" \
        > "$PREFIX/lib/cmake/protobuf/protobuf-config-version.cmake"
    touch "$(done_mark protobuf-config)"
fi

echo "Dipendenze pronte in $PREFIX"
echo "(i sorgenti in $WORK si possono cancellare: rm -rf \"$WORK\")"
