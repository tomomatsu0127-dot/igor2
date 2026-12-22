#pragma rtGlobals=3
#pragma version=1.54
#include ":xrd_project"
#include ":xrd_import"
#include ":xrd_peak"
#include ":xrd_reference"
#include ":xrd_match"
#include ":xrd_graph"
#include ":xrd_ui"
#include ":xrd_v3"
#include ":xrd_v4"
#include ":xrd_v41"
#include ":xrd_v42"
#include ":xrd_v44"
#include ":xrd_v45"
#include ":xrd_lattice"
#include ":xrd_v50"
#include ":xrd_profile"
#include ":xrd_v51"
#include ":xrd_v52"
#include ":xrd_v53"
#include ":xrd_detect"
#include ":xrd_v70"
#include ":xrd_v71"
#include ":xrd_v72"
#include ":xrd_autofind"
#include ":xrd_library"
#include ":xrd_experiment"
#include ":xrd_plotworkspace"
#include ":xrd_v80_styles"
#include ":xrd_v80_ui"
#include ":xrd_v81"
#include ":xrd_plot81"
#include ":xrd_v82"
#include ":xrd_manage100"
#include ":xrd_register100"
#include ":xrd_view100"
#include ":xrd_manager100"
#include ":xrd_ui110"
#include ":xrd_tree110"
#include ":xrd_folders150"
#include ":xrd_entry110"
#include ":xrd_legend110"
#include ":xrd_ui120"
#include ":xrd_ui123"
#include ":xrd_modal124"
#include ":xrd_modal125"
#include ":xrd_compare126"
#include ":xrd_workflow127"
#include ":xrd_reference120"
#include ":xrd_transfer120"
#include ":xrd_v130"
#include ":xrd_v131"
#include ":xrd_v132"
#include ":xrd_lattice_trend"
#include ":xrd_figure141"
#include ":xrd_arrows142"
#include ":xrd_markers145"
#include ":xrd_figure143"
#include ":xrd_sync143"
#include ":xrd_review143"
#include ":xrd_plot153"
#include <Peak AutoFind>

// XRD Workbench v1.5.4; Igor Pro 9+. Load this entry point only.
Menu "XRD Workbench"
    "プロジェクト画面へ/F6", XRD_Open()
    "作業領域に合わせる", XRD151_Fit()
    "保存図を全形式で一括出力...", XRD154_ExportAll()
    "プロジェクト・測定データ一覧...", XRD80_ProjectManager()
    "プロジェクトを追加...", XRD_NewProjectUI()
    "測定データを追加...", XRD_ImportDialog()
    "測定データを完全削除...", XRD131_PurgeUI()
    "オプション...", XRD100_ViewOptions()
    "ピーク検出の初期値...", XRD127_DefaultsPanel()
    Submenu "編集"
        "元に戻す (Ctrl+Z)", XRD_Undo()
        "やり直す (Ctrl+Shift+Z)", XRD_Redo()
    End
End

Menu "Experiment設定"
    "保存・自動保存...", XRD_SaveSettingsPanel()
    "グラフの初期値（縦横比・強度軸・濃さ）...", XRD143_DefaultsUI()
    "作図マーカーのオフセット初期値...", XRD145_DefaultUI()
End

Menu "参照値"
    "共通参照ライブラリを開く...", XRD80_LibraryPanel()
    "参照データを追加...", XRD_ChooseReference()
    "typeごとの使用カードを選ぶ...", XRD_TypePanel()
    "使用中の相の色・記号...", XRD_StylePanel()
    "旧プロジェクトの色・記号を選ぶ...", XRD80_StyleConflicts()
End

Function XRD_Open()
    XRD_Init()
    if(XRD100_RecoveryGuard()<0)
        return -1
    endif
    XRD150_CompactCommittedTransactions()
    XRD144_ApplyOpenTicks()
    Execute/P/Q "XRD80_CheckLibraryAdditions()"
    Execute/P/Q "XRD80_OfferStyleConflicts()"
    if(DataFolderExists("root:Packages:XRDWorkbench:UI"))
        Variable/G root:Packages:XRDWorkbench:UI:livePending=0
        Variable/G root:Packages:XRDWorkbench:UI:liveBusy=0
    endif
    if(WinType("XRDWorkbench")==7)
        if(!XRD120_CanRefresh())
            Variable result=XRD_Panel()
            if(XRD131_ReadyPanel())
                DoWindow/F XRDWorkbench
            endif
            return result
        endif
        SetWindow XRDWorkbench userdata(XRDAdoptPending)="0"
        DoWindow/F XRDWorkbench
        XRD151_StartWatch()
        XRD151_Fit()
        XRD_RequestLive()
        return 0
    endif
    // XRD_Init above already upgraded every measurement for this open.
    XRD_RecoverySettings()
    Variable/G root:Packages:XRDWorkbench:Recovery:saving=0
    Variable/G root:Packages:XRDWorkbench:Recovery:busy=0
    Variable/G root:Packages:XRDWorkbench:Recovery:queued=0
    XRD_Panel()
End

Function XRD_NewProjectUI()
    return XRD127_NewProjectPanel()
End
