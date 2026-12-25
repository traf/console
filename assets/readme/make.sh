#!/bin/zsh
# Draws the README's pictures in pictures/ as SVG. Run it after changing how a card looks or reads.
#
# render.swift draws them with the app's own sizes, colors, fonts and icons, for light, dark, desktop and phone.
set -e; cd ${0:A:h}; mac=../../apps/mac; app=build/Sources/Render
rm -rf build/Sources; mkdir -p $app pictures
cp -R $mac/Sources/ConsoleKit build/Sources/; cp $mac/Sources/Console/Interface/{PageState,Style/{Theme,EdgeFade},Components/DotMatrix}.swift render.swift $app/; cp Package.swift build/
mv $app/render.swift $app/main.swift
# The app keeps these to itself: an icon's artwork, and fonts as AppKit's, which can be turned into outlines.
sed -i '' 's/private var svg/public var svg/' build/Sources/ConsoleKit/Support/Icon.swift
sed -i '' 's/var squareSVG/public var squareSVG/' build/Sources/ConsoleKit/Support/SquareIcon.swift
sed -i '' -e 's/^struct Dotted/public struct Dotted/' -e 's/^    init(/    public init(/' -e 's/^    func path/    public func path/' build/Sources/ConsoleKit/Support/DottedImage.swift
sed -i '' -e 's/enum Typeface/@MainActor enum Typeface/' -e 's/private static func geist(\(.*\)) -> Font {/static func geist(\1) -> NSFont {/' \
  -e 's/return Font(\(NSFont(descriptor: descriptor, size: size)\).*/return \1!/' $app/Theme.swift
swift build --package-path build -q
build/.build/debug/Render $mac/Resources/Fonts pictures
