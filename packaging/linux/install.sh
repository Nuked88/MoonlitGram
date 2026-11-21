#!/usr/bin/env bash
# Installa MoonlitGram per l'utente corrente (niente sudo), separato dal
# Telegram ufficiale: ID app io.github.nuked88.moonlitgram, dati in
# ~/.local/share/MoonlitGram.
#
#   ~/.local/opt/moonlitgram/MoonlitGram          eseguibile
#   ~/.local/bin/moonlitgram                      comando da terminale
#   ~/.local/share/applications/<id>.desktop      voce nel menu
#   ~/.local/share/icons/hicolor/*/apps/<id>.png  icone
#
# Opzioni: --desktop (icona sulla Scrivania), --dock (preferiti GNOME),
#          --uninstall (rimuove programma e voci, NON i dati/le sessioni)
set -euo pipefail

APP_ID=io.github.nuked88.moonlitgram
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BUILT="$ROOT/desktop/out/linux/bin/Telegram"
OPT="$HOME/.local/opt/moonlitgram"
BIN="$HOME/.local/bin/moonlitgram"
APPS="$HOME/.local/share/applications"
ICONS="$HOME/.local/share/icons/hicolor"
DESKTOP_DIR="$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")"

want_desktop=0 want_dock=0 uninstall=0
for a in "$@"; do
    case "$a" in
        --desktop) want_desktop=1 ;;
        --dock) want_dock=1 ;;
        --uninstall) uninstall=1 ;;
        *) echo "opzione sconosciuta: $a" >&2; exit 2 ;;
    esac
done

favs_edit() { # add|remove
    local favs new
    favs="$(gsettings get org.gnome.shell favorite-apps 2>/dev/null)" || return 0
    new="$(python3 -c '
import ast, sys
l = ast.literal_eval(sys.argv[1]); x = sys.argv[2]
if sys.argv[3] == "add" and x not in l: l.append(x)
if sys.argv[3] == "remove": l = [i for i in l if i != x]
print(l)' "$favs" "$APP_ID.desktop" "$1")"
    gsettings set org.gnome.shell favorite-apps "$new"
}

if [ "$uninstall" = 1 ]; then
    rm -rf "$OPT"
    rm -f "$BIN" "$APPS/$APP_ID.desktop" "$DESKTOP_DIR/$APP_ID.desktop" \
          "$HOME/.local/share/dbus-1/services/$APP_ID.service"
    find "$ICONS" -name "$APP_ID*.png" -o -name "$APP_ID*-symbolic.svg" 2>/dev/null | xargs -r rm -f
    favs_edit remove
    update-desktop-database "$APPS" 2>/dev/null || true
    echo "MoonlitGram rimosso (i dati restano in ~/.local/share/MoonlitGram)."
    exit 0
fi

[ -x "$BUILT" ] || { echo "Manca $BUILT: esegui prima packaging/linux/build.sh" >&2; exit 1; }

echo "==> Eseguibile"
install -Dm755 -s "$BUILT" "$OPT/MoonlitGram"
mkdir -p "$(dirname "$BIN")"
ln -sf "$OPT/MoonlitGram" "$BIN"

echo "==> Icone"
for s in 16 32 48 64 128 256 512; do
    d="$ICONS/${s}x${s}/apps"
    mkdir -p "$d"
    magick "$ROOT/branding/moonlitgram-icon.png" -resize "${s}x${s}" "$d/$APP_ID.png"
done
gtk-update-icon-cache -q -t "$ICONS" 2>/dev/null || true

echo "==> Voce nel menu"
sed -e "s|^TryExec=.*|TryExec=$OPT/MoonlitGram|" \
    -e "s|^Exec=MoonlitGram|Exec=$OPT/MoonlitGram|" \
    "$ROOT/desktop/lib/xdg/$APP_ID.desktop" > "$APPS/$APP_ID.desktop"
update-desktop-database "$APPS" 2>/dev/null || true

# Il .desktop ha DBusActivatable=true: GNOME avvia l'app chiedendo a D-Bus il
# nome $APP_ID, quindi serve il file di servizio, altrimenti icona e menu non
# aprono nulla (senza errori visibili).
echo "==> Servizio D-Bus"
DBUS_DIR="$HOME/.local/share/dbus-1/services"
mkdir -p "$DBUS_DIR"
printf '[D-BUS Service]\nName=%s\nExec=%s\n' "$APP_ID" "$OPT/MoonlitGram" \
    > "$DBUS_DIR/$APP_ID.service"
# Il bus di sessione rilegge i servizi solo su richiesta.
gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
    --method org.freedesktop.DBus.ReloadConfig >/dev/null 2>&1 || true

if [ "$want_desktop" = 1 ]; then
    install -Dm755 "$APPS/$APP_ID.desktop" "$DESKTOP_DIR/$APP_ID.desktop"
    gio set "$DESKTOP_DIR/$APP_ID.desktop" metadata::trusted true 2>/dev/null || true
    echo "    icona sulla Scrivania"
fi
if [ "$want_dock" = 1 ]; then
    favs_edit add
    echo "    aggiunto ai preferiti della barra"
fi

echo "Fatto. Avvia dal menu oppure con: moonlitgram"
