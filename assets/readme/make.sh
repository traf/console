#!/bin/zsh
# Draws the README's pictures in docs/readme as SVG. Run it after changing how a card looks or reads.
#
# render.swift draws them with the app's own sizes, colors, fonts and icons, for light, dark, desktop and phone.
set -e; cd ${0:A:h}; root=../..; app=build/Sources/Render
rm -rf build/Sources; mkdir -p $app $root/docs/readme
cp -R $root/Sources/ConsoleKit build/Sources/; cp $root/Sources/Console/Interface/Style/Theme.swift render.swift $app/; cp Package.swift build/
mv $app/render.swift $app/main.swift
# The app keeps these to itself: an icon's artwork, and fonts as AppKit's, which can be turned into outlines.
sed -i '' 's/private var svg/public var svg/' build/Sources/ConsoleKit/Support/Icon.swift
sed -i '' -e 's/enum Typeface/@MainActor enum Typeface/' -e 's/private static func geist(\(.*\)) -> Font {/static func geist(\1) -> NSFont {/' \
  -e 's/return Font(\(NSFont(descriptor: descriptor, size: size)\).*/return \1!/' $app/Theme.swift
swift build --package-path build -q
build/.build/debug/Render $root/Resources/Fonts $root/docs/readme
