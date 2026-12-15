# City Drive draft fixture

This is an independent finite intersection demonstration, not a complete
city or Good Driver replacement. Original box-mesh car and road geometry;
no upstream assets copied. Uses merged camera, telemetry and input adapters.

Native:
    make toolchain
    make check
    make run RUN_ARGS=res://demos/city_drive/main.tscn

Player starts at rest, accelerates toward cruise; W accelerates, S brakes,
J/L/K requests left/right/straight. Right branch is a deliberately wrong
turn relative to the destination; prompt recalculates to "No route" since
this finite fixture has no return link. Straight route reaches destination.
Observe red/green gate and crossing NPC. Hold brake and gas; brake wins.
Switch keyboard/touch using the button, hold brake with one finger and
tap a turn with another, release outside, background/foreground and check
input clearing. Pause and reset. Inspect telemetry N/A for all unavailable
physical fields. Reset the finite fixture to repeat.

For Web acceptance use disposable checkout, replace only the bootstrap
main scene path in project.godot with res://demos/city_drive/main.tscn,
then make serve-web and open http://127.0.0.1:8765/ in Chromium. For native
export in that checkout run make linux and build/linux/drive3d.x86_64.
Discard main scene change afterwards. Run standard make smoke-native and
make smoke-web independently (bootstrap coverage only).

Known gaps: no lane changes, indicator lifecycle, roundabout, city-loop
reroute, production rear clearance, full stop/yield or differential replay
acceptance. Hard safety holds are intentionally conservative. No manual
native or Web validation has been performed.
