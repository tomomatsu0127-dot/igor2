# 旧版整理 — 2026-11-28 JST

Branch codex/cleanup-mh-old-20261128。現行MH VSM Analyzer v2.5.0。
- 利用者の依頼で旧版リリースとbaseline_v2.1.2をチェックアウトから削除。旧ソースは整理前のcodex/mh-v2.5.0のGit履歴に保持。
- Desktopの現行QS-MH.pxpとv2.5.0のIPFはSHA-256一致。旧版整理後にコピーから別Igor 9.05で再読込し、HMH_OpenPanelがRTE0。
- XRDを含む整理全体は158件をごみ箱へ移動。記録はDesktop/Igor2_XRD/旧版整理記録_20261128.md。

# WORK_STATUS

2026-11-09 JST / MH VSM Analyzer v2.5.0

- Branch codex/mh-v2.5.0, base c6d31c1756c42e10a56fbf91c177b59852d64026.
- Experiment-wide figure settings for geometry, legend style, typography and R.T. Visibility and offsets persist with the Experiment. Open and later figures adopt the same settings.
- One compact legend textbox supports top samples, top arrows and right arrows. Numeric unary minus renders as U+2212; source names and measurement records stay intact.
- Igor Pro 9.05: 44 native assertions passed. Verified synthetic exports, axes, existing annotation preservation, fresh-process settings reopen, maximized overlay and a legacy archived graph using shared style.
- Compared 276 existing records and 1,284 field groups with zero differences on the desktop Experiment copy. Applied to QS-MH.pxp with a separate exact v2.4.0 backup. No real measurement files or Experiments in the repository.
