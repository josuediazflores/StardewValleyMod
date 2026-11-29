#!/bin/bash
set -e

# ── Colors ───────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

log()   { echo -e "${CYAN}[INFO]${NC}  $1"; }
ok()    { echo -e "${GREEN}[ OK ]${NC}  $1"; }
warn()  { echo -e "${YELLOW}[WARN]${NC}  $1"; }
err()   { echo -e "${RED}[ERR]${NC}  $1"; exit 1; }

# ── Config ───────────────────────────────────────────────────
GDRIVE_FILE_ID="1BLXVLp_l_fi-p6-0aDJ9_4pKGa9XAeDc"
STEAM_DIR="$HOME/Library/Application Support/Steam/steamapps/common/Stardew Valley"

# ── Find game ────────────────────────────────────────────────
find_game() {
    GAME_DIR=""
    if [ -d "$STEAM_DIR" ]; then
        GAME_DIR="$STEAM_DIR"
    else
        VDF="$HOME/Library/Application Support/Steam/steamapps/libraryfolders.vdf"
        if [ -f "$VDF" ]; then
            while IFS= read -r line; do
                if [[ "$line" =~ \"path\"[[:space:]]+\"(.+)\" ]]; then
                    alt="${BASH_REMATCH[1]}/steamapps/common/Stardew Valley"
                    [ -d "$alt" ] && GAME_DIR="$alt" && break
                fi
            done < "$VDF"
        fi
    fi

    if [ -z "$GAME_DIR" ]; then
        warn "Could not find Stardew Valley automatically."
        read -rp "Enter the full path to your Stardew Valley folder: " GAME_DIR
        [ -d "$GAME_DIR" ] || err "Path not found: $GAME_DIR"
    fi

    SMAPI_DIR="$GAME_DIR/Contents/MacOS"
    if [ -f "$GAME_DIR/Stardew Valley.dll" ]; then SMAPI_DIR="$GAME_DIR"; fi
    [ -f "$SMAPI_DIR/Stardew Valley.dll" ] && [ -f "$SMAPI_DIR/Stardew Valley.deps.json" ] ||
        err "Select the Stardew Valley game folder containing Stardew Valley.dll."
    MODS_DIR="$SMAPI_DIR/Mods"
}

# Prepare a complete replacement next to Mods so the final renames stay on one volume.
install_modpack() (
    archive=$1
    mods=$2
    stage="${mods}.smm-setup"
    backup=""
    [ ! -L "$mods" ] || err "Mods is a symbolic link. Choose a regular game Mods folder."
    mkdir "$stage" || err "Another setup is active or an unfinished setup remains at $stage."
    cleanup() {
        if [ -n "$backup" ] && [ ! -e "$mods" ] && [ -d "$backup" ]; then
            mv "$backup" "$mods" || warn "Restore your previous mods from $backup."
        fi
        rm -rf "$stage"
    }
    trap cleanup EXIT
    trap 'exit 1' INT TERM HUP
    mkdir "$stage/new" "$stage/extracted"
    unzip -q "$archive" -d "$stage/extracted"
    [ -z "$(find "$stage/extracted" -type l -print -quit)" ] || err "Mod archive contains a symbolic link."

    # Keep the installed SMAPI mods and any loose files the original setup retained.
    shopt -s nullglob dotglob
    for item in "$mods"/*; do
        if [ ! -d "$item" ] || [ "$(basename "$item")" = ConsoleCommands ] || [ "$(basename "$item")" = SaveBackup ]; then
            cp -pPR "$item" "$stage/new/"
        fi
    done
    find "$stage/extracted" -type f -iname manifest.json -print0 > "$stage/manifests"
    count=0
    while IFS= read -r -d '' manifest; do
        folder=$(dirname "$manifest")
        name=$(basename "$folder")
        case "$name" in ConsoleCommands|SaveBackup)
            [ ! -d "$stage/new/$name" ] || continue ;;
        esac
        id=""
        for key in UniqueID UniqueId uniqueID uniqueId uniqueid; do
            if id=$(plutil -extract "$key" raw -expect string -o - -- "$manifest" 2>/dev/null); then break; fi
            id=""
        done
        [ -n "$id" ] || err "Missing or invalid UniqueID in $manifest"
        [ ! -e "$stage/new/$name" ] && [ ! -L "$stage/new/$name" ] || err "Duplicate mod folder: $name"
        cp -pR "$folder" "$stage/new/$name"
        count=$((count + 1))
    done < "$stage/manifests"
    [ "$count" -gt 0 ] || err "The archive contains no installable mods."

    if [ -e "$mods" ]; then
        backup="${mods}_backup_$(date +%Y%m%d_%H%M%S)_$$"
        [ ! -e "$backup" ] || err "Backup already exists: $backup"
        mv "$mods" "$backup"
    fi
    mv "$stage/new" "$mods"
    [ -z "$backup" ] || ok "Previous mods backed up to $backup"
)

# ── Setup command ────────────────────────────────────────────
cmd_setup() {
    TMP_DIR="$(mktemp -d)"
    trap 'rm -rf "$TMP_DIR"' EXIT

    echo ""
    echo -e "${BOLD}${CYAN}Stardew Valley Mod Setup — macOS${NC}"
    echo "════════════════════════════════════════"

    # 1. Find game
    log "Looking for Stardew Valley..."
    find_game
    ok "Found at: $GAME_DIR"

    # 2. Install SMAPI
    log "Checking for SMAPI..."
    if [ -x "$SMAPI_DIR/StardewModdingAPI" ] && [ -f "$SMAPI_DIR/StardewModdingAPI.deps.json" ]; then
        ok "SMAPI is already installed"
    else
        log "Downloading latest SMAPI..."
        RELEASE_JSON=$(curl -fsSL "https://api.github.com/repos/Pathoschild/SMAPI/releases/latest")
        RELEASE_TAG=$(plutil -extract tag_name raw -o - -- - <<< "$RELEASE_JSON")
        VERSION=${RELEASE_TAG#v}
        [[ "$VERSION" =~ ^[0-9]+([.][0-9]+)+$ ]] || err "Unrecognized SMAPI release: $RELEASE_TAG"
        SMAPI_URL="https://github.com/Pathoschild/SMAPI/releases/download/$RELEASE_TAG/SMAPI-$VERSION-installer.zip"
        curl -fL "$SMAPI_URL" -o "$TMP_DIR/smapi.zip" --progress-bar
        unzip -q "$TMP_DIR/smapi.zip" '*/internal/macOS/*' -d "$TMP_DIR/smapi"
        INSTALLER="$TMP_DIR/smapi/SMAPI $VERSION installer/internal/macOS/SMAPI.Installer"
        [ -x "$INSTALLER" ] || err "Could not find the macOS SMAPI installer."
        TMPDIR="$TMP_DIR" "$INSTALLER" --install --no-prompt --game-path "$SMAPI_DIR"
        [ -x "$SMAPI_DIR/StardewModdingAPI" ] && [ -f "$SMAPI_DIR/StardewModdingAPI.deps.json" ] ||
            err "SMAPI installation did not finish."
        ok "SMAPI installed"
    fi

    # 4. Install gdown if needed
    if ! command -v gdown &>/dev/null; then
        log "Installing gdown (Google Drive downloader)..."
        pip3 install --break-system-packages --quiet gdown 2>/dev/null || \
        pip3 install --quiet gdown 2>/dev/null || \
        err "Could not install gdown. Run: pip3 install gdown"
        ok "gdown installed"
    fi

    # 5. Download mods from Google Drive
    log "Downloading mod pack from Google Drive..."
    ZIP_PATH="$TMP_DIR/mods.zip"
    gdown "https://drive.google.com/uc?id=$GDRIVE_FILE_ID" -O "$ZIP_PATH"
    file "$ZIP_PATH" | grep -qi "zip" || err "Download failed — not a zip. Make sure the Drive link is set to 'Anyone with the link'."
    ok "Download complete"

    install_modpack "$ZIP_PATH" "$MODS_DIR"

    # 7. Summary
    echo ""
    echo -e "${BOLD}${GREEN}Setup complete!${NC}"
    echo "────────────────────────────────────────"
    echo -e "  Game:  ${CYAN}$GAME_DIR${NC}"
    echo -e "  Mods:  ${CYAN}$MODS_DIR${NC}"
    echo ""
    echo "  Installed mods:"
    find "$MODS_DIR" -mindepth 1 -maxdepth 1 -type d | sort | while read -r d; do
        echo -e "    ${GREEN}✓${NC} $(basename "$d")"
    done
    echo ""
    echo -e "  ${BOLD}To play, run:${NC}  bash ~/stardew-mods.sh play"
    echo -e "  If mods are blocked by macOS, run: ${YELLOW}xattr -cr \"$MODS_DIR\"${NC}"
    echo ""
}

# ── Play command ─────────────────────────────────────────────
cmd_play() {
    find_game

    echo ""
    echo -e "  ${BOLD}Stardew Valley Launcher${NC}"
    echo "  ───────────────────────"
    echo "  1) Vanilla (no mods)"
    echo "  2) Modded (SMAPI + mods)"
    echo ""
    read -rp "  Choose [1/2]: " choice

    case "$choice" in
        2)
            if [ -f "$SMAPI_DIR/StardewModdingAPI" ]; then
                echo "Launching with SMAPI..."
                cd "$SMAPI_DIR"
                ./StardewModdingAPI
            elif [ -f "$SMAPI_DIR/StardewModdingAPI.dll" ]; then
                echo "Launching with SMAPI (.NET)..."
                cd "$SMAPI_DIR"
                dotnet StardewModdingAPI.dll
            else
                err "SMAPI not found. Run: bash ~/stardew-mods.sh setup"
            fi
            ;;
        *)
            echo "Launching vanilla Stardew Valley..."
            cd "$SMAPI_DIR"
            ./"Stardew Valley" "$@"
            ;;
    esac
}

# ── Main ─────────────────────────────────────────────────────
case "${1:-}" in
    setup)
        cmd_setup
        ;;
    play)
        cmd_play
        ;;
    *)
        echo ""
        echo -e "${BOLD}Stardew Valley Mod Manager${NC}"
        echo ""
        echo "  Usage:"
        echo "    bash stardew-mods.sh setup   Install SMAPI + mods (run once)"
        echo "    bash stardew-mods.sh play    Launch vanilla or modded"
        echo ""
        ;;
esac
