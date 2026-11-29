# Stardew Mod Manager

A native macOS mod manager for Stardew Valley with Nexus Mods integration, modpack profiles, and a Stardew-themed UI.

[![Download for macOS](https://img.shields.io/github/v/release/josuediazflores/StardewValleyMod?label=Download%20for%20macOS&style=for-the-badge&color=5D8A3C)](https://github.com/josuediazflores/StardewValleyMod/releases/latest/download/Stardew.Mod.Manager.zip)

> **Requires macOS 14 or later.** The published v2.2.0 download requires Apple Silicon. Builds from this branch support Apple Silicon and Intel. Install [SMAPI](https://smapi.io) from the app during setup to play with mods.

---

## Install

1. Click the **Download for macOS** button above
2. Unzip the downloaded file
3. Drag `Stardew Mod Manager.app` to your Applications folder
4. Open it — future updates install automatically from within the app

Notarized releases open normally with no extra steps.

> **Older or unsigned builds only:** if macOS says the app "is damaged and can't be opened," you have an un-notarized build. Clear the quarantine flag, then reopen:
> ```bash
> xattr -cr ~/Downloads/Stardew\ Mod\ Manager.app
> ```
> (Adjust the path if you unzipped it elsewhere.) This step is **not** needed for notarized releases.

---

## Features

**Mod Management**
- Enable, disable, and delete mods with one click
- Bulk select to enable, disable, or delete multiple mods at once
- Undo accidental deletes within 6 seconds
- Keep settings when duplicate mods are consolidated. If two copies have different settings, the alternate file is saved beside `config.json` as `config.previous.json` or a numbered variant.
- Drag & drop ZIP files or folders to import
- Active modpack stays in sync when you toggle mods

**Modpack Profiles**
- Save different mod configurations and switch instantly
- Export as `.smm` files or copy to clipboard to share with friends
- Compare profiles side-by-side

**Nexus Mods Integration**
- Browse trending, latest, and search mods with infinite scroll
- Essentials tab with curated must-have mods for new players
- Paste a Nexus URL to auto-download and install
- Click "Download with Manager" on Nexus (NXM protocol support)

**Quality of Life**
- Welcome guide walks you through setup on first launch
- Toast notifications confirm every action
- Sound effects for feedback (toggleable in Settings)
- Auto-updates from within the app
- Stardew and Pink theme options
- Auto-detects game path from Steam, Mac App Store, or GOG

---

## Screenshots

### Modpack Profiles
![Modpacks](screenshots/modpacks.png)

### Installed Mods
![Mods](screenshots/mods.png)

### Browse Nexus
![Browse Nexus](screenshots/nexus.png)

---

## Building from Source

Install the Xcode Command Line Tools. The build script produces a universal app and `build/Stardew.Mod.Manager.zip`. Local builds use an ad hoc signature by default.

```bash
git clone https://github.com/josuediazflores/StardewValleyMod.git
cd StardewValleyMod
bash build-app.sh
open "build/Stardew Mod Manager.app"
```

---

For a local candidate with a specific version, run `SMM_BUILD_VERSION=2.2.1 bash build-app.sh`. To sign locally for distribution, set `SMM_SIGN_IDENTITY` to the name of your Developer ID Application certificate. The publishing command also requires a matching Git version tag and a `SMM_NOTARY_PROFILE` for Apple's notary service. It verifies notarization before uploading the ZIP. Use the same verified ZIP for the GitHub and Nexus downloads.

---

## Scripts (Legacy)

The original shell/PowerShell scripts for one-command mod installation are still available:

<details>
<summary>macOS script</summary>

```bash
curl -sL "https://raw.githubusercontent.com/josuediazflores/StardewValleyMod/main/stardew-mods.sh" -o ~/stardew-mods.sh && chmod +x ~/stardew-mods.sh
bash ~/stardew-mods.sh setup
bash ~/stardew-mods.sh play
```
</details>

<details>
<summary>Windows script</summary>

```powershell
Invoke-WebRequest -Uri "https://raw.githubusercontent.com/josuediazflores/StardewValleyMod/main/stardew-mods.ps1" -OutFile "$HOME\stardew-mods.ps1"
powershell -ExecutionPolicy Bypass -File "$HOME\stardew-mods.ps1" setup
powershell -ExecutionPolicy Bypass -File "$HOME\stardew-mods.ps1" play
```
</details>

---

## License

Provided as-is. All mods belong to their respective authors — check individual mod pages on [NexusMods](https://www.nexusmods.com/stardewvalley) for licenses and credits.
