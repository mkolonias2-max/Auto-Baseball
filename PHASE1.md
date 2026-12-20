# Phase 1 initial implementation (not accepted)
Open project.godot in Godot 4 and run Battle. Console shows plate appearances. Run headless: godot --headless --path . --script tests/test_runner.gd.

Files: project.godot config; data/rules.json tuning; data/players.json illustrative lineups; simulation/at_bat_resolver.gd pitch decisions; baserunner.gd advancement; inning_state_machine.gd ending rules; match_engine.gd state and event stream; scenes/battle.* frame adapter; tests/test_runner.gd smoke tests.

Manual: run twice and compare logs; change a fixture stat and compare; inspect final score and extra innings. Pending: full baseball rules, relief substitutions, individual box scores, strategy, causal modifier breakdown, complete JSON manifest, calibration, compile verification. No phase 2 work until approval.

Confirmed later design: fixed 50 historical avatars, randomly selected shared season forms revealed before bans, shared avatar mastery. Five forms per avatar proposed; no seasonal additions.
