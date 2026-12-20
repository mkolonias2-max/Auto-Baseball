# Auto Baseball

Godot 4.x, GDScript only, offline landscape Android target. No external art or plugins.

## Approved concept
Manage fictional professional competitors who draft prime historical baseball avatars before each game. Include Tim Lincecum (2008–2010). Nine innings, unlimited extra innings and normal walk-offs. Three-game series with competitor rotation restrictions and persistent bullpen fatigue. All tactical decisions precede the match.

## Architecture
Pure seeded simulation, JSON-driven balance, signal-driven presentation, no global RNG. Pitch-by-pitch behavioral model with causal event traces. Frame-budgeted presentation adapter. Separate historical ratings from competitor mastery and competitive balance.

## Phase gates
1. Text-only deterministic match engine, base advancement, inning rules, box scores and tests.
2. Historical avatar pool and competitor mastery.
3. Pick/ban, AI drafting, scouting and lineup validation.
4. Series rotation and fatigue.
5. Weekly management and facilities.
6. Negotiated transfers, contracts and finances.
7. Progression, rookie draft, moving meta and persistence.
8. Signal-driven presentation.
9. Balance, performance and Android packaging.

Each phase requires manifest, source, run instructions, tests and user sign-off before the next phase. No phase is considered complete until verified.

## Phase 1 acceptance
Same seed and inputs yield identical event logs; legal regulation and extra-inning endings; correct walk-offs and forced advancement; pitch count and fatigue; behavioral stat sensitivity; reconciled box scores; headless Godot tests; no scene dependencies in simulation. Historical data and distribution rights remain to be verified.
