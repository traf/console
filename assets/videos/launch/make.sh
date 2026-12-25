#!/bin/zsh
# Console's launch video: one continuous shot, ray traced in three parts that are kept in build/.
#
#   ./make.sh              Film whatever is missing, then add words and sound
#   ./make.sh lid          Film one part again (open, lid or desk), then finish
#   ./make.sh all          Film every part again
#   ./make.sh draft …      The same, small and rough, into build/draft.mp4
#
# Where things are: src/film.swift is the timing, camera and words. src/desk.swift is the display, src/laptop.swift
# the laptop, src/trace.metal the light. sound/ is the soundtrack. art/ is drawn by the app itself.
set -e; cd ${0:A:h}; mkdir -p build
swiftc -suppress-warnings -O -swift-version 5 src/*.swift -o build/film & swiftc -suppress-warnings -O -swift-version 5 sound/*.swift -o build/sound & wait
[[ $1 == draft ]] && { mode=draft; out=build/draft.mp4; shift } || { mode=final; out=console-launch.mp4 }
[[ $1 == all ]] && set -- open lid desk
want=($@); for s in open lid desk; do [[ -f build/$mode/$s.mov ]] || want+=$s; done
(( $#want )) && build/film shoot ${(u)want} $mode
build/sound build/sound.wav; build/film finish $out build/sound.wav $mode; rm -f $out.sb-*(N)  # macOS leaves its unfinished copy
