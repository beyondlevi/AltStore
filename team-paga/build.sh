#!/bin/bash
# Compila o AltServer e o AltStore "Team Paga" a partir do branch classic do AltStore.
# Testado em 13/12/2026: macOS com Xcode 27.2, iPad Pro (iPadOS 27).
# Uso: ./team-paga/build.sh   (rodar na raiz do repositorio)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${OUT:-$HOME/iloader-build}"          # o AltServer patcheado procura o IPA em ~/iloader-build/AltStore-TeamPaga.ipa
P="$ROOT/team-paga/patches"
cd "$ROOT"
mkdir -p "$OUT"

apply() { # aplica um patch so se ainda nao estiver aplicado
  local dir="$1" patch="$2"
  if (cd "$dir" && git apply --reverse --check "$patch" 2>/dev/null); then echo "ja aplicado: $(basename "$patch")";
  else (cd "$dir" && git apply "$patch") && echo "aplicado: $(basename "$patch")"; fi
}

echo "== Submodulos"
git submodule update --init --recursive

echo "== Patches"
apply "$ROOT" "$P/altstore-team-paga.patch"   # seletor de team (AltServer e AltStore) + IPA local
apply "$ROOT" "$P/altstore-pbxproj.patch"     # AltSign estatico (o dinamico nao linka no Xcode 27)
apply "$ROOT/Dependencies/AltSign" "$P/altsign.patch"  # SMS 2FA em JSON (HTTP 415) + linkagem do ldid

echo "== Alvos minimos aceitos pelo Xcode 27 (iOS 15, macOS 12) nas dependencias"
find . -name project.pbxproj -not -path "./AltStore.xcodeproj/*" -print0 | while IFS= read -r -d '' f; do
  perl -pi -e 's/IPHONEOS_DEPLOYMENT_TARGET = (8|9|1[0-4])(\.\d+)?;/IPHONEOS_DEPLOYMENT_TARGET = 15.0;/g; s/MACOSX_DEPLOYMENT_TARGET = (10\.\d+|11(\.\d+)?);/MACOSX_DEPLOYMENT_TARGET = 12.0;/g' "$f"
done
sed -i '' 's/^IPHONEOS_DEPLOYMENT_TARGET = 14.0/IPHONEOS_DEPLOYMENT_TARGET = 15.0/' Dependencies/AltSign/Dependencies/corecrypto/config/corecrypto.xcconfig

echo "== libcurl.a: refaz o arquivo so com arm64 (o linker novo recusa membros desalinhados)"
L=Dependencies/libcurl/libcurl.a
if lipo -info "$L" | grep -q "Architectures in the fat file"; then
  T=$(mktemp -d); lipo "$L" -thin arm64 -output "$T/thin.a"; mkdir "$T/o"
  (cd "$T/o" && ar x ../thin.a && libtool -static -o ../curl.a ./*.o 2>/dev/null)
  cp "$T/curl.a" "$L"
fi

[ -f "$HOME/.cargo/env" ] && source "$HOME/.cargo/env"

echo "== AltStore (iOS)"
xcodebuild -workspace AltStore.xcworkspace -scheme AltStore -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' -derivedDataPath "$OUT/dd-ios" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build | tail -3

rm -rf "$OUT/fix" && mkdir -p "$OUT/fix" && cp -R "$OUT/dd-ios/Build/Products/Release-iphoneos/AltStore.app" "$OUT/fix/"
A="$OUT/fix/AltStore.app"
# Marca os binarios como SDK 26.2 (igual ao oficial): com SDK 27 o iPadOS aborta em layouts antigos de UICollectionView.
for b in "$A/AltStore" "$A/PlugIns/AltWidgetExtension.appex/AltWidgetExtension" "$A"/Frameworks/*.framework/*; do
  [ -f "$b" ] || continue
  file "$b" | grep -q Mach-O || continue
  mn=$(vtool -show-build "$b" | awk '/minos/{print $2; exit}')
  vtool -set-build-version ios "$mn" 26.2 -replace -output "$b.tmp" "$b" 2>/dev/null && mv "$b.tmp" "$b"
done
/usr/libexec/PlistBuddy -c "Set :DTSDKName iphoneos26.2" "$A/Info.plist" 2>/dev/null || true
# Assinatura ad hoc COM entitlements: sem eles o AltServer nao libera o App Group e o app fecha ao abrir.
for f in "$A"/Frameworks/*.framework; do codesign -f -s - "$f" >/dev/null; done
codesign -f -s - --entitlements AltWidget/AltWidgetExtension.entitlements "$A/PlugIns/AltWidgetExtension.appex"
codesign -f -s - --entitlements AltStore/AltStore.entitlements "$A"
rm -rf "$OUT/ipa" && mkdir -p "$OUT/ipa/Payload" && cp -R "$A" "$OUT/ipa/Payload/"
(cd "$OUT/ipa" && rm -f ../AltStore-TeamPaga.ipa && zip -qry ../AltStore-TeamPaga.ipa Payload)
echo "IPA: $OUT/AltStore-TeamPaga.ipa"

echo "== AltServer (macOS)"
xcodebuild -workspace AltStore.xcworkspace -scheme AltServer -configuration Release \
  -derivedDataPath "$OUT/dd-mac" CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual \
  DEVELOPMENT_TEAM="" PROVISIONING_PROFILE_SPECIFIER="" build | tail -3

D="$OUT/AltServer (Team Paga).app"
rm -rf "$D" && cp -R "$OUT/dd-mac/Build/Products/Release/AltServer.app" "$D"
# Sem atualizacao automatica: o Sparkle trocaria esta copia pela oficial.
/usr/libexec/PlistBuddy -c "Delete :SUFeedURL" "$D/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Delete :SUEnableAutomaticChecks" "$D/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :SUEnableAutomaticChecks bool false" "$D/Contents/Info.plist"
codesign --force --deep -s - "$D"
echo "AltServer: $D"
echo "Pronto. Feche o AltServer oficial antes de abrir o (Team Paga)."
