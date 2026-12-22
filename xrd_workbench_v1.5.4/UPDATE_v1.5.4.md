## v1.5.4
- Default marker size 5 instead of 3; migrate former defaults once. Preserve other sizes.
- Export 4 aspect ratios, each with/without legend and normal/1.5x markers, plus two standalone legends where applicable. PNG 300 dpi.
- Batch export all saved plot recipes through new button/menu; source recipe copied before formatting.
- No raw measurement or assignment edits.
- Marker clearance: automatic per-trace floor 1.2*marker size+2 pt, with larger existing user offsets retained; export copies include legacy and zero-offset recipes. Normal interactive zero remains explicit apex.

- Export-only composition range -0.1 through 0.4 inclusive; no invented samples. Only first plotted numeric composition has x =. Legacy labels normalized; unknown compositions excluded unless resolved by measurement metadata. Batch user cancellation propagates after temporary-resource cleanup.
