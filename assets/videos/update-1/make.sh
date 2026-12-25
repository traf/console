#!/bin/zsh
# The video of what's new since 1.3, made like ../launch: same laptop, light and synth, its own film.
#
#   ./make.sh              Film whatever is missing, then add words and sound
#   ./make.sh light        Film one part again (open, light or desk), then finish
#   ./make.sh all          Film every part again
#   ./make.sh draft …      The same, small and rough, into build/draft.mp4
#
# src/film.swift is the timing, camera and words, src/desk.swift the display, sound/ the score. art/ is drawn by the
# app's own views.
set -e; cd ${0:A:h}; mkdir -p build; launch=../launch
swiftc -suppress-warnings -O -swift-version 5 src/*.swift $launch/src/{kit,laptop,main,tracer}.swift -o build/film &
swiftc -suppress-warnings -O -swift-version 5 sound/main.swift $launch/sound/synth.swift -o build/sound & wait
[[ $1 == draft ]] && { mode=draft; out=build/draft.mp4; shift } || { mode=final; out=console-update-1.mp4 }
[[ $1 == all ]] && set -- open light desk
want=($@); for s in open light desk; do [[ -f build/$mode/$s.mov ]] || want+=$s; done
(( $#want )) && build/film shoot ${(u)want} $mode
build/sound build/sound.wav; build/film finish $out build/sound.wav $mode; rm -f $out.sb-*(N)  # macOS leaves its unfinished copy
