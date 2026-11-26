#!/bin/zsh
# usage: ./build.sh            build build/Glide-Mouse.app (apple silicon + intel)
#        ./build.sh install    build, copy to /Applications and relaunch
#        ./build.sh zip        build and pack build/Glide-Mouse.zip for a release
#        ./build.sh test       run the engine self-test
set -e
cd "$(dirname "$0")"

flags=(-swift-version 5 -framework AppKit -framework ServiceManagement)

if [[ "$1" == "test" ]]; then
    out=build/test
    rm -rf $out && mkdir -p $out
    swiftc -Onone -parse-as-library -swift-version 5 Sources/Engine.swift Tests/*.swift -o $out/engine-test
    $out/engine-test
    exit
fi

app=build/Glide-Mouse.app
rm -rf $app
mkdir -p $app/Contents/MacOS $app/Contents/Resources
for arch in arm64 x86_64; do
    swiftc -Osize -wmo $flags -target $arch-apple-macos14.0 -Xlinker -dead_strip \
        Sources/Engine.swift Sources/main.swift -o build/Glide-Mouse-$arch
done
lipo -create build/Glide-Mouse-arm64 build/Glide-Mouse-x86_64 -output $app/Contents/MacOS/Glide-Mouse
strip -x $app/Contents/MacOS/Glide-Mouse
cp Resources/Info.plist $app/Contents/

if [[ ! -f build/AppIcon.icns ]]; then
    set=build/AppIcon.iconset
    mkdir -p $set
    swiftc Resources/icon.swift -o build/make-icon
    build/make-icon build/icon-1024.png
    for s in 16 32 128 256 512; do
        sips -z $s $s build/icon-1024.png --out $set/icon_${s}x${s}.png >/dev/null
        sips -z $((s * 2)) $((s * 2)) build/icon-1024.png --out $set/icon_${s}x${s}@2x.png >/dev/null
    done
    iconutil -c icns $set -o build/AppIcon.icns
fi
cp build/AppIcon.icns $app/Contents/Resources/

# A stable signing identity keeps the Accessibility grant across local rebuilds.
# Release zips are always ad-hoc signed so they never carry a personal certificate.
identity="-"
if [[ "$1" == "install" ]]; then
    identity=$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development|Developer ID/ {print $2; exit}')
    identity=${identity:--}
fi
codesign --force --sign "$identity" $app

if [[ "$1" == "zip" ]]; then
    rm -f build/Glide-Mouse.zip
    ditto -c -k --keepParent $app build/Glide-Mouse.zip
    echo "packed build/Glide-Mouse.zip"
fi

if [[ "$1" == "install" ]]; then
    pkill -x Glide-Mouse || true
    rm -rf /Applications/Glide-Mouse.app
    cp -R $app /Applications/
    open /Applications/Glide-Mouse.app
    echo "installed /Applications/Glide-Mouse.app"
fi
