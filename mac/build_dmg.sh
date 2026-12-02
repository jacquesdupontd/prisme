#!/bin/bash
# PRISME · construit Prisme.app puis Prisme.dmg, et se vérifie à chaque étape.
#   bash mac/build_dmg.sh
# Options :  ARCH=arm64|x86_64  VERSION=1.0.0  SIGN_IDENTITY="-"  (certificat
#            auto-signé local : SIGN_IDENTITY="Prisme Local Signing")
set -euo pipefail

APP="Prisme"; PRODUCT="Prisme"; BUNDLE="com.prisme.recorder"
VERSION="${VERSION:-1.0.2}"; BUILD="${BUILD:-1}"; MIN_OS="13.0"
ARCH="${ARCH:-arm64}"; SIGN_IDENTITY="${SIGN_IDENTITY:--}"

ROOT="$(cd "$(dirname "$0")" && pwd)"
DEPOT="$(cd "$ROOT/.." && pwd)"   # racine du dépôt : mac/ n’en est qu’un sous-dossier
DIST="$ROOT/dist"
die(){ printf '\n  \033[31mERREUR\033[0m  %s\n\n' "$*" >&2; exit 1; }
say(){ printf '\n  \033[38;5;215m==>\033[0m %s\n' "$*"; }

[ "$(uname -s)" = "Darwin" ] || die "Ce script ne tourne que sous macOS."
command -v swift    >/dev/null || die "swift introuvable — installe Xcode ou « xcode-select --install »."
command -v codesign >/dev/null || die "codesign introuvable (Command Line Tools)."
command -v plutil   >/dev/null || die "plutil introuvable."
command -v hdiutil  >/dev/null || die "hdiutil introuvable."
xcrun --sdk macosx --show-sdk-path >/dev/null 2>&1 || die "SDK macOS introuvable."
[ -f "$ROOT/Package.swift" ] || die "Package.swift introuvable à côté de ce script."

WORK="$(mktemp -d "${TMPDIR:-/tmp}/prisme.XXXXXXXX")"
cleanup(){ rm -rf "$WORK"; }; trap cleanup EXIT
STAGE="$WORK/stage"; APPDIR="$STAGE/$APP.app"
C="$APPDIR/Contents"; M="$C/MacOS"; R="$C/Resources"; PL="$C/Info.plist"
EXE="$M/$APP"
mkdir -p "$M" "$R" "$DIST"

say "Compilation SwiftPM · release · $ARCH"
LOG="$WORK/build.log"

# ── SDK et macros SwiftUI ────────────────────────────────────────────────────
# Cas mesuré (MacBook Pro M1, Command Line Tools seules, SDK par défaut macOS 27) :
# le SDK le plus récent installé est plus récent que la chaîne de macros SwiftUI de
# la machine → « external macro implementation type 'SwiftUIMacros.StateMacro' could
# not be found ». Avec un SDK 26.x, tout passe. Le script le détecte et relance
# tout seul ; s'il n'y a aucun SDK 13 → 26 sur le Mac, il le dit clairement.
sdk_candidates(){   # SDK macOS 13…26 installés, du plus récent au plus ancien
  for p in /Library/Developer/CommandLineTools/SDKs/MacOSX*.sdk \
           /Applications/Xcode*.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX*.sdk; do
    [ -d "$p" ] || continue
    v="$(basename "$p" .sdk)"; v="${v#MacOSX}"
    major="${v%%.*}"; minor="${v#*.}"; [ "$minor" = "$v" ] && minor=0
    case "$major" in ''|*[!0-9]*) continue ;; esac        # ignore MacOSX.sdk (symlink)
    case "$minor"  in ''|*[!0-9]*) minor=0 ;; esac        # 26.5.1, 26.beta… → 26.000
    [ "$major" -ge 13 ] && [ "$major" -le 26 ] || continue
    printf '%d.%03d\t%s\n' "$major" "$minor" "$p"        # clé à largeur fixe : tri exact
  done | sort -r | cut -f2-
}

try_build(){   # $1 = SDK (vide = SDK par défaut)
  if [ -n "${1:-}" ]; then
    ( cd "$ROOT" && SDKROOT="$1" swift build -c release --arch "$ARCH" --product "$PRODUCT" \
        -Xswiftc -sdk -Xswiftc "$1" )
  else
    ( cd "$ROOT" && swift build -c release --arch "$ARCH" --product "$PRODUCT" )
  fi
}

SDK_USED=""
if ! try_build "" >"$LOG" 2>&1; then
  if grep -qE "SwiftUIMacros|external macro implementation|macro declaration has no implementation" "$LOG"; then
    say "SDK par défaut refusé par les macros SwiftUI · recherche d'un SDK macOS 13 → 26"
    sed -n '1,4p' "$LOG" | sed 's/^/      /'
    FB="$(sdk_candidates | head -1)"
    [ -n "$FB" ] || die "les macros SwiftUI ne se chargent pas avec le SDK par défaut $(xcrun --sdk macosx --show-sdk-path 2>/dev/null || echo '?'), et ce Mac n'a aucun SDK macOS 13 → 26. Installe Xcode (ou « xcode-select --install ») puis relance."
    say "Nouvel essai avec $(basename "$FB")"
    try_build "$FB" >"$LOG" 2>&1 || { cat "$LOG" >&2; die "la compilation échoue aussi avec $FB."; }
    SDK_USED="$FB"
  else
    cat "$LOG" >&2
    die "la compilation a échoué (log ci-dessus)."
  fi
fi
[ -n "$SDK_USED" ] && export SDKROOT="$SDK_USED"   # même SDK pour --show-bin-path

BINDIR="$( cd "$ROOT" && swift build -c release --arch "$ARCH" --show-bin-path )"
BIN="$BINDIR/$PRODUCT"
[ -x "$BIN" ] || die "Binaire introuvable : $BIN"
install -m 755 "$BIN" "$EXE"

say "Info.plist"
cat > "$PL" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$APP</string>
  <key>CFBundleDisplayName</key><string>$APP</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE</string>
  <key>CFBundleExecutable</key><string>$APP</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_OS</string>
  <key>LSUIElement</key><false/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
  <key>NSScreenCaptureUsageDescription</key>
  <string>Prisme enregistre un bureau, un écran ou une fenêtre.</string>
  <key>NSAudioCaptureUsageDescription</key>
  <string>Prisme enregistre le son de la sortie audio par défaut, sans périphérique agrégé.</string>
</dict>
</plist>
EOF
# ── icône de l'app : le PNG maître devient un .icns ─────────────────────────
# sips et iconutil sont livrés avec macOS (Command Line Tools comprises) : aucune
# dépendance à installer. La source de vérité reste assets/prisme-icon.svg, le maître
# assets/prisme-icon-1024.png étant régénéré par « python3 tools/make_icon.py ».
MAITRE="$DEPOT/assets/prisme-icon-1024.png"
[ -s "$MAITRE" ] || die "maître d'icône absent : $MAITRE"
say "Icône : .iconset → .icns (sips + iconutil)"
ICONSET="$WORK/$APP.iconset"; mkdir -p "$ICONSET"
# nomenclature exigée par iconutil : taille logique · pixels physiques
for spec in 16x16:16 16x16@2x:32 32x32:32 32x32@2x:64 128x128:128 128x128@2x:256 \
            256x256:256 256x256@2x:512 512x512:512 512x512@2x:1024; do
  nom="${spec%%:*}"; px="${spec##*:}"
  sips -z "$px" "$px" "$MAITRE" --out "$ICONSET/icon_${nom}.png" >/dev/null \
    || die "sips a échoué sur ${px} px."
done
iconutil -c icns "$ICONSET" -o "$R/$APP.icns" || die "iconutil a échoué (vérifie la nomenclature de l'iconset)."
[ -s "$R/$APP.icns" ] || die "$APP.icns n'a pas été produit."
/usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string $APP" "$PL" >/dev/null
printf '     icône fabriquée : %s · %s\n' "$APP.icns" "$(du -h "$R/$APP.icns" | awk '{print $1}')"

say "Contrôles structurels du bundle"
plutil -lint "$PL" >/dev/null || die "Info.plist invalide."
pv(){ /usr/libexec/PlistBuddy -c "Print :$1" "$PL" 2>/dev/null; }
[ "$(pv CFBundleIdentifier)"  = "$BUNDLE" ] || die "CFBundleIdentifier incohérent."
[ "$(pv CFBundleExecutable)"  = "$APP"    ] || die "CFBundleExecutable incohérent avec le nom du binaire."
[ "$(pv CFBundlePackageType)" = "APPL"    ] || die "CFBundlePackageType doit être APPL (LaunchServices)."
[ "$(pv CFBundleIconFile)" = "$APP" ] || die "CFBundleIconFile doit valoir « $APP » : sans cette clé, macOS ignore l'icône."
[ -s "$R/$APP.icns" ] || die "$APP.icns absent du bundle : rien dans le Finder ni dans le Dock."
[ -x "$EXE" ] || die "Exécutable absent ou non exécutable."
ARCHS="$(lipo -archs "$EXE" 2>/dev/null || true)"
case "$ARCHS" in *"$ARCH"*) : ;; *) die "Architecture inattendue : ${ARCHS:-inconnue} (attendu $ARCH)." ;; esac
say "Bundle ok · arch $ARCHS · macOS min $MIN_OS"

# ── signature : l'app n'est plus touchée après cette étape ──
say "Signature : $SIGN_IDENTITY"
codesign --force --sign "$SIGN_IDENTITY" --timestamp=none "$APPDIR" || die "codesign a échoué."
codesign --verify --deep --strict --verbose=1 "$APPDIR" || die "Signature invalide."

say "Diagnostic Gatekeeper (un refus est normal sans compte développeur)"
if spctl --assess --type execute --verbose=2 "$APPDIR" 2>/dev/null; then
  echo "     Gatekeeper : accepté."
else
  echo "     Gatekeeper : non notarisé → autorisation manuelle possible à la première ouverture."
fi

say "DMG"
ln -sfh /Applications "$STAGE/Applications"
DMG="$WORK/$APP.dmg"
hdiutil create -volname "$APP" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null || die "hdiutil create a échoué."
hdiutil verify "$DMG" >/dev/null || die "DMG corrompu."

say "Vérification du bundle à l'intérieur du DMG"
MNT="$WORK/mnt"; mkdir -p "$MNT"
hdiutil attach -readonly -nobrowse -mountpoint "$MNT" "$DMG" >/dev/null || die "montage impossible."
trap 'hdiutil detach "$MNT" >/dev/null 2>&1 || true; cleanup' EXIT
codesign --verify --deep --strict "$MNT/$APP.app" || die "le bundle contenu dans le DMG n'est pas valide."
hdiutil detach "$MNT" >/dev/null
trap cleanup EXIT

mv -f "$DMG" "$DIST/$APP.dmg"
( cd "$DIST" && shasum -a 256 "$APP.dmg" > "$APP.dmg.sha256" )

cat <<EOF

  ┌─────────────────────────────────────────────────────────────┐
     Prisme.dmg est prêt et vérifié.

     $(cd "$DIST" && pwd)/$APP.dmg          ($(du -h "$DIST/$APP.dmg" | awk '{print $1}') )
     empreinte  $(cd "$DIST" && cut -d' ' -f1 "$APP.dmg.sha256" | cut -c1-16)…

     1. Ouvre le DMG, glisse Prisme dans Applications.
     2. Ouvre Prisme. Si macOS refuse : Réglages Système → Confidentialité
        et sécurité → bouton « Ouvrir quand même » (macOS 15), puis relance.
        (Copie construite par toi-même, à la main :
           xattr -dr com.apple.quarantine /Applications/Prisme.app )
     3. Accepte « Enregistrement de l'écran » → Prisme se relance.

     Permission bloquée après une recompilation ?
           tccutil reset ScreenCapture $BUNDLE
  └─────────────────────────────────────────────────────────────┘
EOF
