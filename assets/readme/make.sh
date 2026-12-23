#!/bin/zsh
# Draws the README's pictures in docs/readme, from the app's own views. Run it after changing how a card looks or reads.
#
# render.swift draws the cards with made-up numbers, page.html lays them out, for light, dark, desktop and phone.
set -e; cd ${0:A:h}; root=../..; app=build/Sources/Render
rm -rf build/Sources; mkdir -p $app build/cards $root/docs/readme
cp -R $root/Sources/ConsoleKit build/Sources/; cp -R $root/Sources/Console/{Interface,Guide} $app/
cp $root/Sources/Console/App/{Login,Updater}.swift $app/; cp render.swift $app/main.swift; cp Package.swift build/
# Off screen there's no desktop to blur, no Liquid Glass, and switches draw as if the window were inactive.
sed -i '' 's/view.state = .active/view.isHidden = true/' $app/Interface/Style/Backdrop.swift
sed -i '' 's/\.glassEffect(.*/.glass(Theme.Palette.glassOn, in: Circle())/' $app/Interface/Components/IconButton.swift
sed -i '' 's/\.edgeFade()/.overlay { if card.isOn { OnSwitch() } }/' $app/Interface/Components/CardSwitch.swift
# The panel is near black in dark. Here it's clear, so page.html can give it the same tone as the tiles, as in light.
sed -i '' 's/panel = Glass(dark: ([^)]*), [^)]*))/panel = Glass(dark: (tone(1, 0), tone(1, 0))/' $app/Interface/Style/Theme.swift
swift build --package-path build -q
build/.build/debug/Render $PWD $root/Resources/Fonts $root/docs/readme
