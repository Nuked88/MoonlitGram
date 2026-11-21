#!/usr/bin/env bash
# Compila MoonlitGram desktop per Linux con le librerie di sistema (Debian 13)
# più quelle di Libraries/linux (vedi build-deps.sh).
#
# Credenziali Telegram, in ordine di priorità:
#   1. variabili d'ambiente TDESKTOP_API_ID / TDESKTOP_API_HASH
#   2. android/local.properties (telegram.api_id / telegram.api_hash), come su Windows
#   3. altrimenti credenziali pubbliche di TEST di tdesktop (solo per sviluppo)
#
# Uso: packaging/linux/build.sh            (JOBS=N per limitare i processi)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="$ROOT/desktop"
OUT="$SRC/out/linux"
PREFIX="$ROOT/Libraries/linux"
# ~1.5-2 GB di RAM per processo sui file più pesanti: non usare tutti i core.
JOBS="${JOBS:-12}"

for d in ada rnnoise tde2e tg_owt; do
    if [ ! -f "$PREFIX/.done-$d" ]; then
        echo "Manca la dipendenza '$d': esegui prima packaging/linux/build-deps.sh" >&2
        exit 1
    fi
done

prop() { # chiave -> valore da android/local.properties
    local f="$ROOT/android/local.properties"
    [ -f "$f" ] || return 0
    sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$f" | tail -n1 | tr -d '\r'
}

API_ID="${TDESKTOP_API_ID:-$(prop telegram.api_id)}"
API_HASH="${TDESKTOP_API_HASH:-$(prop telegram.api_hash)}"
if [ -n "$API_ID" ] && [ -n "$API_HASH" ]; then
    echo "==> Credenziali di produzione (api_id $API_ID)"
    API_ARGS=(-DTDESKTOP_API_TEST=OFF "-DTDESKTOP_API_ID=$API_ID" "-DTDESKTOP_API_HASH=$API_HASH")
else
    echo "==> ATTENZIONE: credenziali non trovate, uso quelle di TEST di tdesktop."
    echo "    Per la build definitiva crea android/local.properties con"
    echo "    telegram.api_id=... e telegram.api_hash=... e rilancia."
    API_ARGS=(-DTDESKTOP_API_TEST=ON)
fi

# Patch di compatibilità per le librerie di Debian (es. Qt 6.8) sui submodule
# upstream che non fanno parte della fork: packaging/linux/patches/<percorso
# del submodule dentro desktop/>/*.patch. Applicate solo se non lo sono già.
PATCHES="$ROOT/packaging/linux/patches"
while IFS= read -r -d '' p; do
    rel="${p#"$PATCHES"/}"
    sub="$SRC/$(dirname "$rel")"
    if git -C "$sub" apply --reverse --check "$p" 2>/dev/null; then
        continue
    fi
    echo "==> Patch $rel"
    git -C "$sub" apply "$p"
done < <(find "$PATCHES" -name '*.patch' -print0 2>/dev/null | sort -z)

# Debian mette gli strumenti Qt (qsb) in /usr/lib/qt6/bin, fuori dai percorsi
# cercati da tdesktop.
EXTRA=()
for q in /usr/lib/qt6/bin/qsb /usr/lib/qt6/libexec/qsb; do
    if [ -x "$q" ]; then EXTRA+=("-DQSB_EXECUTABLE=$q"); break; fi
done

LAUNCHER=()
if command -v ccache >/dev/null; then
    LAUNCHER=(-DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache)
fi

echo "==> Configurazione"
cmake -S "$SRC" -B "$OUT" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_PREFIX_PATH="$PREFIX" \
    -DDESKTOP_APP_USE_PACKAGED=ON \
    -DDESKTOP_APP_DISABLE_AUTOUPDATE=ON \
    -DDESKTOP_APP_DISABLE_CRASH_REPORTS=ON \
    "${LAUNCHER[@]}" \
    "${EXTRA[@]}" \
    "${API_ARGS[@]}"

[ "${CONFIGURE_ONLY:-0}" = 1 ] && exit 0

echo "==> Compilazione con $JOBS processi"
cmake --build "$OUT" --target Telegram --parallel "$JOBS"

echo "==> Fatto: $OUT/bin/Telegram"
echo "    Installa con: packaging/linux/install.sh"
