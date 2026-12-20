# Auto Baseball
A native Godot 4 baseball management auto-battler, continuing commit `d552d9d8`.
This is a playable 0.1.2 Best Fit preview, not a 1.0 release.

## Play
Open `project.godot` in Godot 4 (verified with 4.8) and press F6 on
`scenes/clubhouse.tscn`, or F5 to launch the project. New careers start without operators. Use **Recruit operators**
and sign a full squad from the opening market, or hire the recommended squad.
Opening Day requires three starters, a usable bullpen and nine distinct hitters.
Press **Open the draft
room**, choose your bans, then draft each position in order: SP, RP, 1B, 2B, 3B, SS, C, LF, CF, RF, DH.
The operator panel shows each eligible operator’s position rating and fatigue.
Tap an operator to open their profile without leaving the draft. **Auto finish draft**
compares the fit of each available legend across every open position, reserves
scarce roles for both clubs, and keeps any choices you already made. Operators
are assigned as a whole lineup from their position ratings and fatigue, not
by picking a preferred historical legend. You can still change pitchers. The lineup
and tactics scroll separately, with **Play ball** pinned below both panels. **Play ball** opens live coverage. **Sim to final** uses the exact same
engine in short, frame-budgeted batches. **Open box score** shows inning and
player totals. After game three, choose how to spend your weekly attention on
training, marketing or rest. The weekly league distribution helps cover the
original squad; spending on facilities and new operators still comes from cash.
The game saves locally after results and weekly
decisions. Use an isolated XDG data directory for throwaway testing.

## Files
- `data/avatars.json`: fixed historical pool, five dated forms per avatar. The
  ratings are authored game estimates, not measured historical statistics.
- `data/players.json`: original legacy test fixture.
- `data/rules.json`, `strategy_modifiers.json`, `stat_behaviors.json`: match tuning,
  pregame tactics/lineup synergies, and the behavioral effects of ratings.
- `simulation/draft.gd`: shared seeded forms, two bans per side, snake draft, AI
  drafting and forward legal lineup matching.
- `simulation/match_engine.gd`, `at_bat_resolver.gd`, `baserunner.gd`,
  `inning_state_machine.gd`: standalone simulation, probability traces, totals,
  and seeded pitch, runner and game progression.
- `simulation/career*.gd` and `data/career_rules.json`: fictional operating
  roster separate from avatars, series rotation/fatigue, finances, progression,
  weekly choices, facilities and career persistence.
- `scenes/clubhouse.*`, `scenes/diamond.gd`: playable lifecycle and renderer.
  `scenes/battle.*` preserves the old console replay.
- `tests/`: original fixture, draft, match regression, career, and clubhouse
  entry-point test scripts.

## Verify
```sh
export XDG_DATA_HOME="$(mktemp -d)"
export XDG_CACHE_HOME="$(mktemp -d)"
for script in tests/test_runner.gd tests/test_match_regression.gd tests/test_draft.gd tests/test_career.gd tests/test_clubhouse.gd tests/test_mobile.gd; do
  XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . --script "$script" || exit $?
done
```

The game is a simplified baseball simulator. Player ratings are not statistically
calibrated; complex baseball plays, graphical pitching/fielding, full historical
provenance and performance testing on Android are not claimed. Source goes
through a native Godot editor and CLI, not a browser wrapper.

### Android preview
Install matching Godot 4.8 export templates, Java 21 and Android SDK 36. Set the
SDK/Java paths in Godot Editor Settings and supply your own release signing
credentials locally. Import with `godot --headless --path . --editor --import`,
then run `godot --headless --path . --export-release Android /path/to/Auto-Baseball.apk`.
The app opens in landscape. The shipped preview
is offline and does not request network access. The mobile preview installs
as Auto Baseball Best Fit alongside the previous previews. Prior private saves remain with those apps. No signing material is stored
in this repository. An exported, verified APK is not a device-tested APK.

### Long simulation
Use a fresh XDG data directory for each seed and run
`AB_TEST_SEED=12041 godot --headless --path . --script tests/test_clubhouse.gd -- --long`.
This runs 20 full seasons and one extra game through the clubhouse controls,
checks totals and exact save reload, and exercises the default allocation with
a rookie-draft pass each year. It does not evaluate every possible strategy.

## Current boundaries
- The Match Engine is pitch-based but still simplified: no steals, double plays,
  sac flies, defensive substitutions, or measured real-ball trajectories. The
  rendered diamond animates runners. Most fielder/park/platoon interactions
  still need their own simulation and tests.
- Historical avatars remain fixed; their authored season-form ratings are not
  supplied by an official historical dataset. Chronology and labels are not a
  population-level calibration.
- Career uses a six-club domestic league with negotiated operator signings/trades,
  releases and delayed salary charges, a weekly salary cap, and a reverse-order
  rookie draft that can be passed. Operators develop position capability, not
  affinity for a particular historical avatar. Ordinary opponent-only fixtures use a
  lighter seeded model. Contract lengths and promises are represented, but a full
  expiring-contract and promised-appearances lifecycle is not implemented.
- Multiple default-policy careers and a worst-case losing fixture help catch
  weekly payroll regressions. Rival trade pools are capped at 14. Full franchise
  economics and wide strategy calibration are not complete. Android touch
  behavior and on-device performance are unverified.
