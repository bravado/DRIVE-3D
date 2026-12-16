# City Drive — graphical acceptance

Independent scene, original procedural low-poly cars and city geometry; no
Good Driver game logic or assets. Launch:

    make toolchain
    make check
    make run RUN_ARGS=res://demos/city_drive/main.tscn

Default keyboard: W/Up gas, S/Down brake, J/A left, L/D right, K straight,
Z/C change lane left/right, Q/E toggle indicator, Backspace cancel. City-only
bindings; physical Driving Lab mappings unchanged. Automatic cruise starts
from rest. Use Keyboard / touch, Pause / resume, Reset, Next destination.

1. Drive straight to Downtown. Hold gas and brake together; brake wins,
   stopped hold remains stationary, release brake resumes. Watch red/green
   signals, stop line, crossing NPC and the one-second side stop dwell.
2. On approach, Q then Z: signal independently blinks, vehicle moves smoothly
   left, committed path changes only at completion and matching signal cancels.
   C returns when clear; E with C signals right. Cancel before commitment.
   A blocked target must not overlap another vehicle.
3. Reset, select right (L) instead of the straight route. Navigation must
   recalculate to a reachable Downtown route. At the curved roundabout,
   yield to circulating NPC, enter, use K to continue or L to exit at the
   indicated exit. Follow the closed loop back to Downtown. Cycle goals.
4. Observe loop and roundabout NPCs over several cycles. No same-path overlap,
   no conflicting zone admission, no entry into blocked downstream zone.
   Hard safety holds may occur; report stalls and exact path/tick.
5. Pause/resume, reset, focus out and foreground. Confirm pending inputs clear
   and the clock stops while paused. Physical telemetry must remain N/A.
6. Select touch. On landscape and portrait, hold brake + gas simultaneously;
   tap independent lane/turn/signal controls with another finger, release
   outside original region, resume; no stuck input. Test on real phone.
   Browser emulation/synthetic touch is not a physical-device test.

Hosted coverage: tests/assisted/test_city_drive.gd, test_maneuvers.gd,
test_traffic_controls.gd, test_intents.gd and original suites. Xvfb script
tools/capture_city_drive.gd checks keyboard lane transition, real GUI
source-switch click, synthetic two-finger pedals and screenshots at desktop,
landscape and portrait. CI also exports City Drive independently to Web and
checks boot, reload, canvas and viewport sizes, preserving bootstrap/physical
transmission smoke gates. Artifacts are uploaded in export-smoke-evidence.

Manual Web: disposable checkout, replace bootstrap main scene path in
project.godot with res://demos/city_drive/main.tscn, make serve-web and open
http://127.0.0.1:8765/ in Chromium; repeat the controls. For native exported
scene use make linux and build/linux/drive3d.x86_64 in that checkout. Discard
the temporary main scene change afterwards.

Known limitations: exclusive zone and empty-target lane policies are deliberately
conservative; arbitrary saturated traffic liveness, swept collision geometry,
full seeded legacy traffic/avoidability and direct old save migration are not
claimed. Native/Web automated screenshots do not replace human or real-phone
acceptance. Keep draft until relevant CI and owner acceptance are reviewed.
