# Verification / 2026-12-22 JST

- `python xrd_workbench_v1.5.3/tests/check_flow_v152.py`: PASS 61 IPF, 2467 nested flow-control blocks (static check).
- `python xrd_workbench_v1.5.3/tests/check_layout_v153.py`: PASS 61 IPF, 528 tab geometry cases (numerical model only).
- SHA comparison: all 61 candidate main IPF files match installed runtime and source workspace.
- Existing output PNG dimensions from previous session: 2001x2001; 1751x2334; 2334x1751; 1376x2292; legend 657x259. All have 299.9994 dpi metadata (300 dpi). The images were not newly generated in this resumed session; output existence and metadata are not proof of full UI correctness or current compilation.
- `run153.ps1 -Timeout 35 -Log scratch/v153_resume/compile.txt`: isolated process timed out; no fresh native log. Only the isolated process was stopped. Native compile, UI, scientific data comparison, save/reopen, and Google Drive synchronization are UNCONFIRMED. Keep off main.
