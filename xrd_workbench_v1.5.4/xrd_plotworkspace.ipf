#pragma rtGlobals=3
// XRD Workbench v1.2.0: Experiment-wide comparison and independent figure recipes.
// All source paths below are Igor data folders, never external file paths.
Function/S XRD_PlotRoot()
    String base="root:Packages:XRDWorkbench:PlotWorkspace"
    NewDataFolder/O $base
    NewDataFolder/O $(base+":Plots")
    NewDataFolder/O $(base+":UI")
    NewDataFolder/O $(base+":CompareUI")
    XRD_EnsureNumeric(base+":serial",0)
    return base
End

Function/S XRD_PlotOwner(path)
    String path
    Variable at=strsearch(path,":Measurements:",0)
    if(at<0)
        return ""
    endif
    return path[0,at-1]
End

Function/S XRD_AllMeasurementPaths(completedOnly)
    Variable completedOnly
    String projects=XRD_ProjectList(),project,names,path,out=""
    Variable i,j
    for(i=0;i<ItemsInList(projects);i+=1)
        project=XRD100_ProjectAt(projects,i)
        names=XRD_MeasurementOrderList(project)
        for(j=0;j<ItemsInList(names);j+=1)
            path=project+":Measurements:"+StringFromList(j,names)
            XRD_EnsureIdentity(project,path)
            if(!completedOnly || XRD_IsAnalysisComplete(path))
                out+=path+";"
            endif
        endfor
    endfor
    return out
End

Function/S XRD_ComparePaths()
    return XRD120_ComparePaths()
End

Function/S XRD_ComparisonPhases(path)
    String path
    Wave/Z refs=$(path+":Assignments:refIndex")
    String out="",label
    Variable i
    if(WaveExists(refs))
        for(i=0;i<numpnts(refs);i+=1)
            if(refs[i]>0)
                label=XRD_PhaseLabel(refs[i])
                if(WhichListItem(label,out)<0)
                    out+=label+";"
                endif
            endif
        endfor
    endif
    if(!strlen(out))
        return "同定相：未同定"
    endif
    return "同定相："+ReplaceString(";",RemoveEnding(out,";")," / ")
End

Function XRD_CompareSelection()
    return XRD110_ComparePanel()
    XRD_PlotSelectionTable(0)
    String base=XRD_PlotRoot()+":CompareUI",selected=XRD_ComparePaths()
    Wave/T paths=$(base+":paths"),table=$(base+":table")
    Wave flags=$(base+":flags")
    Variable i
    for(i=0;i<numpnts(paths);i+=1)
        flags[i][0]=32+16*(WhichListItem(paths[i],selected)>=0)
    endfor
    PauseUpdate; Silent 1
    String panelState123=XRD123_PanelState("XRDCompareSelection")
    DoWindow/K XRDCompareSelection
    XRD131_KeepPanelSize()
    NewPanel/K=1/N=XRDCompareSelection/W=(55,55,835,555) as "同定中に見比べる試料（全プロジェクト）"
    ModifyPanel/W=XRDCompareSelection fixedSize=0
    DefaultGUIFont/W=XRDCompareSelection all={"Segoe UI",12,0}
    TitleBox help,pos={15,15},frame=0,title="解析中・未解析の試料も比較できます。編集中の試料は必ず表示します。\rプロジェクト名・試料名・同定相をグラフに表示します。"
    ListBox samples,pos={15,70},size={745,350},listWave=$(base+":table"),selWave=$(base+":flags"),mode=1,widths={45,210,300,145}
    Button apply,pos={15,440},size={745,32},title="選んだ試料をライブ比較に表示",proc=XRD_CompareSelectionButton
    XRD123_FinishPanel("XRDCompareSelection",panelState123)
    return 0
End

Function XRD_CompareSelectionButton(ba) : ButtonControl
    STRUCT WMButtonAction &ba
    if(ba.eventCode!=2)
        return 0
    endif
    String base=XRD_PlotRoot(),ui=base+":CompareUI"
    Wave/T paths=$(ui+":paths")
    Wave flags=$(ui+":flags")
    Make/O/T/N=0 $(XRD120_CompareSettings()+":uids")
    Wave/T selected=$(XRD120_CompareSettings()+":uids")
    Variable i,n=0
    for(i=0;i<numpnts(paths);i+=1)
        if(flags[i][0] & 16)
            Redimension/N=(n+1) selected
            selected[n]=XRD80_MeasurementUID(paths[i]);n+=1
        endif
    endfor
    DoWindow/K XRDCompareSelection
    XRD_RequestLive()
    if(WinType("XRDWorkbench"))
        Execute/P/Q "XRD_UpdateSideCompare()"
    endif
    return 0
End

Function XRD_PlotSelectionTable(completedOnly)
    Variable completedOnly
    String base=XRD_PlotRoot()+SelectString(completedOnly,":CompareUI",":UI"),list=XRD_AllMeasurementPaths(0),path,owner
    Variable i,n=ItemsInList(list)
    Make/O/T/N=(n) $(base+":paths"),$(base+":labels")
    Make/O/T/N=(n,4) $(base+":table")
    Make/O/B/U/N=(n,4) $(base+":flags")=0
    Make/O/D/N=(n,4) $(base+":lineStyle")=0
    Wave/T paths=$(base+":paths"),labels=$(base+":labels"),table=$(base+":table")
    Wave flags=$(base+":flags"),styles=$(base+":lineStyle")
    for(i=0;i<n;i+=1)
        path=StringFromList(i,list);owner=XRD_PlotOwner(path)
        paths[i]=path;labels[i]=XRD150_AutoLabel(path)
        table[i][0]="";table[i][1]=XRD_ProjectDisplayName(owner)
        table[i][2]=StrVarOrDefault(path+":displayName","")
        XRD_UpdateAnalysisState(path)
        table[i][3]=StrVarOrDefault(path+":analysisState","未解析")
        flags[i][0]=32;styles[i][0]=1
    endfor
    SetDimLabel 1,0,'使用',table
    SetDimLabel 1,1,'プロジェクト',table
    SetDimLabel 1,2,'試料',table
    SetDimLabel 1,3,'解析状態',table
    XRD_EnsureNumeric(base+":row",-1)
    return n
End

Function/S XRD_PlotChoices()
    String base=XRD_PlotRoot()+":Plots",name,out="新しい図;"
    Variable i=0
    do
        name=GetIndexedObjName(base,4,i)
        if(!strlen(name))
            break
        endif
        out+=name+" | "+StrVarOrDefault(base+":"+name+":displayName",name)+";"
        i+=1
    while(1)
    return out
End

Function XRD_PlotWorkspace()
    if(WinType("XRDPlotWorkspace"))
        ControlInfo/W=XRDPlotWorkspace cloudExportAll154
        if(V_flag)
            XRD131_KeepPanelSize()
            DoWindow/F XRDPlotWorkspace
            return 0
        endif
        // An older saved experiment can restore its obsolete panel.
        DoWindow/K XRDPlotWorkspace
    endif
    if(!XRD131_ReadyPanel())
        XRD_Init()
    endif
    XRD_PlotDefaults()
    XRD143_LoadNewFigureDefaults()
    XRD153_ExportDefaults()
    String base=XRD_PlotRoot()+":UI"
    Variable/G $(base+":livePending81")=0
    XRD_PlotSelectionTable(1)
    String/G $(base+":recipe")=""
    String/G $(base+":title")=XRD141_FigureName("XRD",XRD_Project())
    String/G $(base+":draftLabel")=""
    XRD_EnsureNumeric(base+":spacing",135)
    XRD_EnsureNumeric(base+":offsetMode",1)
    XRD_EnsureNumeric(base+":width",453.543307)
    XRD_EnsureNumeric(base+":height",340.157480)
    XRD_EnsureNumeric(base+":font",24)
    XRD_EnsureNumeric(base+":legendFont",24)
    XRD_EnsureNumeric(base+":xMin",20)
    XRD_EnsureNumeric(base+":xMax",70)
    XRD_EnsureNumeric(base+":yMin",-30)
    XRD_EnsureNumeric(base+":lineWidth",1)
    XRD_EnsureNumeric(base+":red",0)
    XRD_EnsureNumeric(base+":green",0)
    XRD_EnsureNumeric(base+":blue",0)
    PauseUpdate; Silent 1
    String panelState123=XRD123_PanelState("XRDPlotWorkspace")
    XRD131_KeepPanelSize()
    NewPanel/K=1/N=XRDPlotWorkspace/W=(35,35,1005,800) as "作図：全プロジェクトの測定データ"
    ModifyPanel/W=XRDPlotWorkspace fixedSize=0
    SetWindow XRDPlotWorkspace hook(XRDPlotUI)=XRD81_PlotWorkspaceHook
    DefaultGUIFont/W=XRDPlotWorkspace all={"Segoe UI",12,0},popup={"Segoe UI",12,0}
    PopupMenu saved,pos={15,15},title="保存した図",value=XRD_PlotChoices(),proc=XRD_PlotChoice
    Button refresh,pos={220,12},size={150,28},title="測定データの一覧を更新",proc=XRD_PlotButton
    Button addProject153,pos={15,44},size={190,26},title="選択プロジェクトを全追加",proc=XRD153_PlotButton
    Button clear153,pos={215,44},size={100,26},title="全解除",proc=XRD153_PlotButton
    Button ascending153,pos={325,44},size={145,26},title="x 小 → 大",proc=XRD153_PlotButton
    Button descending153,pos={480,44},size={145,26},title="x 大 → 小",proc=XRD153_PlotButton
    CheckBox compact153,pos={640,48},title="先頭だけ x =",variable=$(base+":compactLabels150"),proc=XRD81_PlotOffset
    Button sources,pos={15,74},size={360,23},title="プロジェクトフォルダから試料を選ぶ",proc=XRD81_PlotButton
    Button markerSettings,pos={390,74},size={280,23},title="相のマーカー・色・サイズ",proc=XRD81_PlotButton
    Button legendSettings,pos={685,74},size={265,23},title="凡例の順番",proc=XRD81_PlotButton
    ListBox samples,pos={15,105},size={935,245},listWave=$(base+":table"),selWave=$(base+":flags"),mode=1,widths={45,250,455,145},proc=XRD_PlotSample
    Button up,pos={15,355},size={100,27},title="選択行を上へ",proc=XRD_PlotButton
    Button down,pos={125,355},size={100,27},title="選択行を下へ",proc=XRD_PlotButton
    SetVariable draftLabel,pos={245,359},size={430,24},title="図中の表示名",value=$(base+":draftLabel"),proc=XRD81_PlotSetting
    SetVariable lineWidth,pos={695,359},size={120,24},title="線幅",limits={0.1,10,0.1},value=$(base+":lineWidth"),proc=XRD81_PlotSetting
    PopupMenu color,pos={835,357},title="色",value="*COLORPOP*",proc=XRD81_PlotColor
    Button lineApply,pos={15,392},size={935,26},title="選択行に図中の表示名・線幅・色を適用",proc=XRD_PlotButton
    SetVariable title,pos={15,440},size={935,24},title="図の名前",value=$(base+":title"),proc=XRD81_PlotSetting
    CheckBox offset,pos={15,480},title="縦に並べる（OFFは重ね描き）",variable=$(base+":offsetMode"),proc=XRD81_PlotOffset
    SetVariable spacing,pos={370,479},size={250,24},title="上下の間隔",limits={120,1000,5},value=$(base+":spacing"),proc=XRD81_PlotSetting
    Button details,pos={710,478},size={240,27},title="軸・文字・サイズを設定 ▼",proc=XRD_PlotButton
    SetVariable xMin,pos={15,520},size={210,24},title="2θ 下限 (deg)",value=$(base+":xMin"),proc=XRD81_PlotSetting
    SetVariable xMax,pos={245,520},size={210,24},title="2θ 上限 (deg)",value=$(base+":xMax"),proc=XRD81_PlotSetting
    SetVariable yMin,pos={480,520},size={210,24},title="強度 下限",value=$(base+":yMin"),proc=XRD81_PlotSetting
    SetVariable yMax143,pos={710,520},size={240,24},title="強度 上限（最上段）",value=$(base+":yMax143"),proc=XRD81_PlotSetting
    SetVariable width,pos={15,560},size={210,24},title="幅 (pt)",limits={200,1600,10},value=$(base+":width"),proc=XRD81_PlotSetting
    SetVariable height,pos={245,560},size={210,24},title="高さ (pt)",limits={150,3000,10},value=$(base+":height"),proc=XRD81_PlotSetting
    SetVariable font,pos={480,560},size={210,24},title="軸文字 (pt)",limits={12,48,1},value=$(base+":font"),proc=XRD81_PlotSetting
    SetVariable legendFont,pos={710,560},size={240,24},title="凡例文字 (pt)",limits={12,48,1},value=$(base+":legendFont"),proc=XRD81_PlotSetting
    Button create,pos={380,12},size={190,28},title="新しい図を作成",proc=XRD_PlotButton
    Button update,pos={580,12},size={185,28},title="保存図を再作成",proc=XRD_PlotButton
    Button open,pos={775,12},size={175,28},title="保存した図を開く",proc=XRD_PlotButton
    Button saveNative,pos={15,660},size={455,30},title="Igorで編集した現在の書式を保存",proc=XRD_PlotButton
    Button figureSettings,pos={485,660},size={465,30},title="完成図のサイズ・凡例を調整",proc=XRD_PlotButton
    CheckBox cloud153,pos={15,535},title="Google Drive 自動保存",variable=$(base+":cloud153")
    Button cloudFolder153,pos={300,535},size={220,24},title="保存先を選ぶ",proc=XRD153_PlotButton
    Button cloudExport153,pos={540,535},size={200,24},title="選択図を全形式で出力",proc=XRD153_PlotButton
    Button cloudExportAll154,pos={750,535},size={200,24},title="全保存図を一括出力",proc=XRD153_PlotButton
    XRD110_PlotControls()
    SetVariable markerOffset145,pos={15,597},size={440,24},title="マーカーの最小上方移動 (pt)",limits={0,72,0.5},value=$(base+":markerOffset145"),proc=XRD81_PlotSetting
    Button markerDefault145,pos={710,597},size={240,24},title="この値を新しい図の初期値に",proc=XRD145_DefaultButton
    SetVariable opacity143,pos={485,597},size={210,24},title="重ね描きの濃さ (%)",limits={10,100,5},value=$(base+":opacity143"),proc=XRD81_PlotSetting
    XRD_PlotDetailControls()
    XRD123_FinishPanel("XRDPlotWorkspace",panelState123)
    return 0
End

Function XRD_PlotDefaults()
    String ui=XRD_PlotRoot()+":UI",keys="spacing;offsetMode;width;height;font;legendFont;xMin;xMax;yMin;legendColumns;legendSeparate;lineWidth;row",values="135;1;453.543307;340.157480;24;24;20;70;-30;2;0;1;-1"
    Variable i
    for(i=0;i<ItemsInList(keys);i+=1)
        XRD_EnsureNumeric(ui+":"+StringFromList(i,keys),str2num(StringFromList(i,values)))
    endfor
    XRD_EnsureNumeric(ui+":compactLabels150",1)
    XRD_EnsureNumeric(ui+":yMax143",XRD143_Default("yMax143"))
    XRD_EnsureNumeric(ui+":opacity143",XRD143_Default("opacity"))
    XRD_EnsureNumeric(ui+":markerOffset145",NumVarOrDefault(XRD143_FigureDefaults()+":markerOffset145",6))
    // Apply the requested defaults once to the new-figure draft, not saved recipes.
    if(!NumVarOrDefault(ui+":figureDefaults129",0))
        XRD143_LoadNewFigureDefaults()
        Variable/G $(ui+":figureDefaults129")=1
    endif
    SVAR/Z title=$(ui+":title")
    if(!SVAR_Exists(title))
        String/G $(ui+":title")=XRD141_FigureName("XRD",XRD_Project())
    endif
    return 0
End

Function XRD_PlotQuickCreate(list,title)
    String list,title
    XRD_PlotDefaults()
    XRD143_LoadNewFigureDefaults()
    XRD_PlotSelectionTable(1)
    String ui=XRD_PlotRoot()+":UI",recipe
    Wave/T paths=$(ui+":paths")
    Wave flags=$(ui+":flags")
    Variable i,n=0
    for(i=0;i<numpnts(paths);i+=1)
        if(WhichListItem(paths[i],list)>=0)
            flags[i][0]=48;n+=1
        endif
    endfor
    if(!n)
        DoAlert 0,"作図する測定データを選択してください。"
        return -1
    endif
    String/G $(ui+":title")=title
    recipe=XRD_PlotSaveDraft("")
    if(!strlen(recipe))
        return -1
    endif
    Variable result=XRD_PlotDrawRecipe(recipe,0)
    if(result==0)
        XRD153_AutoExport(recipe)
    endif
    return result
End

Function XRD_PlotSample(lba) : ListBoxControl
    STRUCT WMListboxAction &lba
    XRD81_PlotDrag(lba)
    if(lba.eventCode!=3 && lba.eventCode!=4)
        if(lba.eventCode==13)
            XRD81_QueuePlotLive()
        endif
        return 0
    endif
    String base=XRD_PlotRoot()+":UI"
    Wave/T labels=$(base+":labels")
    Wave style=$(base+":lineStyle")
    if(lba.row<0 || lba.row>=numpnts(labels))
        return 0
    endif
    Variable/G $(base+":row")=lba.row
    String/G $(base+":draftLabel")=labels[lba.row]
    Variable/G $(base+":lineWidth")=style[lba.row][0]
    PopupMenu color,win=XRDPlotWorkspace,popColor=(style[lba.row][1],style[lba.row][2],style[lba.row][3])
    return 0
End

Function XRD_PlotChoice(pa) : PopupMenuControl
    STRUCT WMPopupAction &pa
    if(pa.eventCode!=2)
        return 0
    endif
    String base=XRD_PlotRoot(),ui=base+":UI",name=pa.popStr
    if(pa.popNum==1)
        String/G $(ui+":recipe")=""
        XRD143_LoadNewFigureDefaults()
        return 0
    endif
    Variable separator=strsearch(name," | ",0)
    if(separator>=0)
        name=name[0,separator-1]
    endif
    return XRD_PlotLoadRecipe(base+":Plots:"+name)
End

Function XRD_PlotMoveRow(direction)
    Variable direction
    String ui=XRD_PlotRoot()+":UI"
    Wave/T paths=$(ui+":paths"),labels=$(ui+":labels"),table=$(ui+":table")
    Wave flags=$(ui+":flags"),style=$(ui+":lineStyle")
    NVAR row=$(ui+":row")
    Variable next=row+direction,j,temp
    String text
    if(row<0 || next<0 || next>=numpnts(paths))
        return 0
    endif
    text=paths[row];paths[row]=paths[next];paths[next]=text
    text=labels[row];labels[row]=labels[next];labels[next]=text
    for(j=0;j<4;j+=1)
        text=table[row][j];table[row][j]=table[next][j];table[next][j]=text
        temp=flags[row][j];flags[row][j]=flags[next][j];flags[next][j]=temp
        temp=style[row][j];style[row][j]=style[next][j];style[next][j]=temp
    endfor
    row=next
    XRD110_PlotTrees()
    ListBox samples,win=XRDPlotWorkspace,selRow=next
    return 1
End

Function XRD_PlotButton(ba) : ButtonControl
    STRUCT WMButtonAction &ba
    if(ba.eventCode!=2)
        return 0
    endif
    String base=XRD_PlotRoot(),ui=base+":UI",recipe=StrVarOrDefault(ui+":recipe","")
    Variable row=NumVarOrDefault(ui+":row",-1)
    strswitch(ba.ctrlName)
        case "details":
            Variable/G $(ui+":showDetails")=1-NumVarOrDefault(ui+":showDetails",0)
            XRD_PlotDetailControls()
            break
        case "refresh":
            if(strlen(recipe))
                XRD_PlotLoadRecipe(recipe)
            else
                XRD_PlotSelectionTable(1)
            endif
            break
        case "up":
            XRD_PlotMoveRow(-1)
            break
        case "down":
            XRD_PlotMoveRow(1)
            break
        case "lineApply":
            Wave/T labels=$(ui+":labels")
            Wave style=$(ui+":lineStyle")
            if(row>=0 && row<numpnts(labels))
                labels[row]=StrVarOrDefault(ui+":draftLabel","")
                style[row][0]=NumVarOrDefault(ui+":lineWidth",1)
                ControlInfo/W=XRDPlotWorkspace color
                style[row][1]=V_red;style[row][2]=V_green;style[row][3]=V_blue
            endif
            break
        case "create":
            recipe=XRD_PlotSaveDraft("")
            if(strlen(recipe))
                if(XRD_PlotDrawRecipe(recipe,0)==0)
                    XRD153_AutoExport(recipe)
                endif
            endif
            break
        case "update":
            if(strlen(recipe))
                DoAlert 1,"新しい設定と現在の解析結果から再作成します。Igorで直接編集した書式は置き換わります。続けますか？"
                if(V_flag==1)
                    recipe=XRD_PlotSaveDraft(recipe)
                    if(strlen(recipe))
                        if(XRD_PlotDrawRecipe(recipe,0)==0)
                            XRD153_AutoExport(recipe)
                        endif
                    endif
                endif
            endif
            break
        case "open":
            if(strlen(recipe))
                XRD_PlotDrawRecipe(recipe,1)
            endif
            break
        case "saveNative":
            if(strlen(recipe))
                XRD_PlotCaptureNative(recipe)
            endif
            break
        case "figureSettings":
            XRD_FigurePanel()
            break
    endswitch
    if(cmpstr(ba.ctrlName,"up")==0 || cmpstr(ba.ctrlName,"down")==0 || cmpstr(ba.ctrlName,"lineApply")==0)
        XRD81_QueuePlotLive()
    endif
    return 0
End

Function XRD_PlotDetailControls()
    String ui=XRD_PlotRoot()+":UI",controls="xMin;xMax;yMin;yMax143;width;height;font;legendFont;opacity143;markerOffset145;markerDefault145",control
    Variable i,shown=NumVarOrDefault(ui+":showDetails",0)
    for(i=0;i<ItemsInList(controls);i+=1)
        control=StringFromList(i,controls)
        ModifyControl $control,win=XRDPlotWorkspace,disable=SelectNumber(shown,1,0)
    endfor
    Button details,win=XRDPlotWorkspace,title=SelectString(shown,"軸・文字・サイズを設定 ▼","軸・文字・サイズを閉じる ▲")
    Variable actionsY=535+95*shown
    CheckBox cloud153,win=XRDPlotWorkspace,pos={15,actionsY}
    Button cloudFolder153,win=XRDPlotWorkspace,pos={300,actionsY}
    Button cloudExport153,win=XRDPlotWorkspace,pos={540,actionsY}
    Button cloudExportAll154,win=XRDPlotWorkspace,pos={750,actionsY}
    Button saveNative,win=XRDPlotWorkspace,pos={15,actionsY+50}
    Button figureSettings,win=XRDPlotWorkspace,pos={485,actionsY+50}
    SetVariable legendColumns,win=XRDPlotWorkspace,pos={15,actionsY+100}
    CheckBox legendSeparate,win=XRDPlotWorkspace,pos={245,actionsY+100}
    Button exportLegend,win=XRDPlotWorkspace,pos={655,actionsY+95}
    XRD123_FinishPanel("XRDPlotWorkspace",XRD123_PanelState("XRDPlotWorkspace"))
    return 0
End

Function/S XRD_PlotSaveDraft(recipe,[warnIncomplete])
    String recipe
    Variable warnIncomplete
    String base=XRD_PlotRoot(),ui=base+":UI",path,folder,uid
    Wave/T paths=$(ui+":paths"),labels=$(ui+":labels")
    Wave flags=$(ui+":flags"),style=$(ui+":lineStyle")
    Variable i,n=0
    for(i=0;i<numpnts(paths);i+=1)
        if(flags[i][0] & 16)
            if(!DataFolderExists(paths[i]) || NumVarOrDefault(XRD80_ProjectForMeasurement(paths[i])+":projectDeleted100",0))
                DoAlert 0,"解析状態が変わった試料があります。一覧を更新して選び直してください。"
                return ""
            endif
            n+=1
        endif
    endfor
    Variable low=NumVarOrDefault(ui+":yMin",-30),top=XRD143_PlotUpper(ui,n,NumVarOrDefault(ui+":spacing",135)*NumVarOrDefault(ui+":offsetMode",1))
    if(numtype(low+top) || low>=top)
        XRD124_Alert(0,"強度軸の下限は上限より小さくしてください。")
        return ""
    endif
    if(!XRD145_ValidOffset(NumVarOrDefault(ui+":markerOffset145",0)))
        XRD124_Alert(0,"マーカーオフセットは0～72 ptで入力してください。")
        return ""
    endif
    if(n==0 || NumVarOrDefault(ui+":xMin",20)>=NumVarOrDefault(ui+":xMax",70))
        DoAlert 0,"測定データを1つ以上選び、2θの下限を上限より小さくしてください。"
        return ""
    endif
    String incomplete130=XRD130_IncompletePlot(paths,flags)
    if(strlen(incomplete130) && cmpstr(StrVarOrDefault(recipe+":acknowledgedIncomplete130",""),incomplete130)!=0 && (ParamIsDefault(warnIncomplete) || warnIncomplete))
        if(XRD124_Alert(1,"同定が完了していない測定データが図に含まれます。未同定のピークを含む途中結果です。このまま作図しますか？")!=1)
            return ""
        endif
    endif
    if(!strlen(recipe))
        NVAR serial=$(base+":serial")
        do
            serial+=1
            recipe=base+":Plots:Plot"+num2istr(serial)
        while(DataFolderExists(recipe))
        NewDataFolder/O $recipe
        String/G $(recipe+":plotUID")="plot"+num2istr(serial)
        String owner=XRD_Project()
        String/G $(recipe+":ownerUID")=StrVarOrDefault(owner+":projectUID","")
        String/G $(recipe+":ownerName141")=XRD_ProjectDisplayName(owner)
    endif
    String/G $(recipe+":acknowledgedIncomplete130")=incomplete130
    String/G $(recipe+":displayName")=StrVarOrDefault(ui+":title",XRD141_FigureName("XRD",XRD_Project()))
    String/G $(recipe+":savedAt")=Secs2Date(DateTime,-2)+" "+Secs2Time(DateTime,3)
    String/G $(recipe+":nativeMacro")=""
    String/G $(recipe+":visualOrder81")=""
    Variable/G $(recipe+":stale")=0
    String settings="spacing;offsetMode;width;height;font;legendFont;xMin;xMax;yMin;yMax143;opacity143;legendColumns;legendSeparate;markerOffset145;compactLabels150",key
    Variable j
    for(j=0;j<ItemsInList(settings);j+=1)
        key=StringFromList(j,settings)
        Variable/G $(recipe+":"+key)=NumVarOrDefault(ui+":"+key,0)
    endfor
    Make/O/T/N=(n) $(recipe+":sourceUIDs"),$(recipe+":sourceLabels"),$(recipe+":sourceNames"),$(recipe+":sourceProjects")
    Make/O/D/N=(n,4) $(recipe+":lineStyle")
    Wave/T sourceUIDs=$(recipe+":sourceUIDs"),savedLabels=$(recipe+":sourceLabels"),names=$(recipe+":sourceNames"),projects=$(recipe+":sourceProjects")
    Wave savedStyle=$(recipe+":lineStyle")
    NewDataFolder/O $(recipe+":Snapshot")
    n=0
    for(i=0;i<numpnts(paths);i+=1)
        if(!(flags[i][0] & 16))
            continue
        endif
        path=paths[i];folder=recipe+":Snapshot:Sample"+num2istr(n+1)
        NewDataFolder/O $folder
        XRD_NormalizeMeasurement(path)
        XRD143_CopySample(path,folder)
        sourceUIDs[n]=XRD80_MeasurementUID(path);savedLabels[n]=labels[i]
        names[n]=StrVarOrDefault(path+":displayName","");projects[n]=XRD_ProjectDisplayName(XRD_PlotOwner(path))
        savedStyle[n][]=style[i][q]
        String/G $(folder+":sourceUID")=sourceUIDs[n]
        String/G $(folder+":sampleNumber129")=StrVarOrDefault(path+":sampleNumber",num2istr(n+1))
        n+=1
    endfor
    String/G $(ui+":recipe")=recipe
    if(WinType("XRDPlotWorkspace"))
        PopupMenu saved,win=XRDPlotWorkspace,value=XRD_PlotChoices()
    endif
    return recipe
End

Function XRD_PlotLoadRecipe(recipe)
    String recipe
    if(!DataFolderExists(recipe))
        return -1
    endif
    String ui=XRD_PlotRoot()+":UI",key,path
    XRD_PlotSelectionTable(1)
    Wave/T paths=$(ui+":paths"),labels=$(ui+":labels"),table=$(ui+":table"),savedUIDs=$(recipe+":sourceUIDs"),savedLabels=$(recipe+":sourceLabels")
    Wave flags=$(ui+":flags"),style=$(ui+":lineStyle"),savedStyle=$(recipe+":lineStyle")
    Variable i,j,k,n=0,temp,savedIndex
    String text,visualOrder=StrVarOrDefault(recipe+":visualOrder81","")
    // Saved order is independent of both project order and current sample names.
    for(i=0;i<numpnts(savedUIDs);i+=1)
        savedIndex=i
        if(ItemsInList(visualOrder)==numpnts(savedUIDs))
            savedIndex=str2num(StringFromList(i,visualOrder))
        endif
        path=XRD80_ResolveMeasurement(savedUIDs[savedIndex]);j=-1
        for(k=n;k<numpnts(paths);k+=1)
            if(cmpstr(paths[k],path)==0)
                j=k
                break
            endif
        endfor
        if(j<0)
            continue
        endif
        text=paths[n];paths[n]=paths[j];paths[j]=text
        text=labels[n];labels[n]=labels[j];labels[j]=text
        for(k=0;k<4;k+=1)
            text=table[n][k];table[n][k]=table[j][k];table[j][k]=text
            temp=style[n][k];style[n][k]=style[j][k];style[j][k]=temp
        endfor
        labels[n]=savedLabels[savedIndex];flags[n][0]=48;style[n][]=savedStyle[savedIndex][q];n+=1
    endfor
    String/G $(ui+":recipe")=recipe
    String/G $(ui+":title")=StrVarOrDefault(recipe+":displayName","")
    String settings="spacing;offsetMode;width;height;font;legendFont;xMin;xMax;yMin;yMax143;opacity143;legendColumns;legendSeparate;markerOffset145;compactLabels150"
    for(i=0;i<ItemsInList(settings);i+=1)
        key=StringFromList(i,settings)
        Variable fallback=SelectNumber(cmpstr(key,"legendColumns")==0,0,2)
        if(cmpstr(key,"compactLabels150")==0)
            fallback=0
        elseif(cmpstr(key,"yMax143")==0)
            fallback=140
        elseif(cmpstr(key,"opacity143")==0)
            fallback=XRD143_Default("opacity")
        endif
        Variable/G $(ui+":"+key)=NumVarOrDefault(recipe+":"+key,fallback)
    endfor
    XRD110_PlotTrees()
    return 0
End

Function XRD_PlotSnapshotPhases(win,recipe,index,offset)
    String win,recipe
    Variable index,offset
    String folder=recipe+":Snapshot:Sample"+num2istr(index+1)
    Wave px=$(folder+":peakAngle"),py=$(folder+":peakHeight"),ids=$(folder+":peakID"),aid=$(folder+":assignmentID"),refs=$(folder+":refIndex")
    XRD_PlotPhaseWaves(win,folder,"S"+num2istr(index+1),px,py,ids,aid,refs,offset)
    Wave/T/Z labels=$(folder+":phaseLabels"),keys=$(folder+":phaseKeys")
    Variable i
    String trace
    if(WaveExists(labels) && WaveExists(keys))
        for(i=0;i<numpnts(refs);i+=1)
            if(refs[i]>0)
                String all129=TraceNameList(win,";",1)
                Variable t129
                for(t129=0;t129<ItemsInList(all129);t129+=1)
                    trace=StringFromList(t129,all129)
                    if(cmpstr(GetUserData(win,"","XRDPhaseSnapshot129_"+trace),folder)==0 && str2num(GetUserData(win,"","Ref_"+trace))==refs[i])
                        SetWindow $win userdata($("Phase_"+trace))=labels[i]
                        SetWindow $win userdata($("PhaseKey_"+trace))=keys[i]
                    endif
                endfor
            endif
        endfor
    endif
    return 0
End

Function XRD_PlotAddPhases(win,path,offset,folder)
    String win,path,folder
    Variable offset
    Wave px=$(path+":Peaks:angle"),py=$(path+":Peaks:height"),ids=$(path+":Peaks:peakID"),aid=$(path+":Assignments:peakID"),refs=$(path+":Assignments:refIndex")
    return XRD_PlotPhaseWaves(win,folder,XRD80_MeasurementUID(path),px,py,ids,aid,refs,offset)
End

Function XRD_PlotPhaseWaves(win,folder,prefix,px,py,ids,aid,refs,offset)
    String win,folder,prefix
    Wave px,py,ids,aid,refs
    Variable offset
    Variable i,j,index,n
    String seen="",trace,rp,existing
    String traces=TraceNameList(win,";",1)
    Variable keepExisting=cmpstr(GetUserData(win,"","XRDExperimentPlot"),"1")==0
    for(i=0;i<numpnts(refs);i+=1)
        index=refs[i]
        if(index<=0 || WhichListItem(num2istr(index),seen)>=0)
            continue
        endif
        seen+=num2istr(index)+";";rp=XRD_ReferencePath(index)
        if(!DataFolderExists(rp))
            continue
        endif
        trace=CleanupName("M"+prefix+"R"+num2istr(index),0)
        Make/O/D/N=(numpnts(px)) $(folder+":"+trace+"X"),$(folder+":"+trace+"Y")
        Wave xx=$(folder+":"+trace+"X"),yy=$(folder+":"+trace+"Y")
        n=0
        for(j=0;j<numpnts(aid);j+=1)
            if(refs[j]!=index)
                continue
            endif
            FindValue/V=(aid[j]) ids
            if(V_value>=0)
                xx[n]=px[V_value];yy[n]=py[V_value]+offset;n+=1
            endif
        endfor
        Redimension/N=(n) xx,yy
        if(!n)
            continue
        endif
        existing=""
        if(keepExisting)
            existing=XRD143_PhaseTrace(win,traces,folder,index)
        endif
        if(strlen(existing))
            continue
        endif
        trace=XRD126_Trace(win,XRD129_PhaseTraceName(folder,index,prefix))
        AppendToGraph/W=$win yy/TN=$trace vs xx
        SetWindow $win userdata($("XRDPhaseSnapshot129_"+trace))=folder
        SetWindow $win userdata($("Ref_"+trace))=num2istr(index)
        SetWindow $win userdata($("Phase_"+trace))=XRD_PhaseLabel(index)
        XRD_ApplyPhaseStyle(win,trace,index)
    endfor
    return 0
End

Function XRD_PlotLegend(win)
    String win
    return XRD110_RenderLegend(win)
End

Function XRD_PlotDrawRecipe(recipe,preserveNative)
    String recipe
    Variable preserveNative
    if(!DataFolderExists(recipe))
        return -1
    endif
    String win="XRDP_"+StrVarOrDefault(recipe+":plotUID","unknown")
    XRD131_KeepPanelSize()
    if(preserveNative && WinType(win))
        XRD144_InwardTicks(win)
        XRD80_RefreshPlotPalette(recipe,win)
        XRD143_SyncOnOpen(recipe)
        XRD145_ApplyMarkerOffset(win)
        DoWindow/F $win
        return 0
    endif
    DoWindow/K $win
    if(preserveNative && XRD_PlotRestoreNative(recipe,win)==0)
        XRD144_InwardTicks(win)
        XRD80_RefreshPlotPalette(recipe,win)
        XRD143_SyncOnOpen(recipe)
        XRD145_ApplyMarkerOffset(win)
        DoWindow/F $win
        return 0
    endif
    Wave/T labels=$(recipe+":sourceLabels")
    Wave style=$(recipe+":lineStyle")
    Variable i,n=numpnts(labels),spacing=NumVarOrDefault(recipe+":spacing",135)*NumVarOrDefault(recipe+":offsetMode",1),offset,upper=XRD143_PlotUpper(recipe,n,spacing),lower=NumVarOrDefault(recipe+":yMin",-30)
    Variable alpha=XRD143_PlotAlpha(recipe)
    String folder,trace,visualOrder=StrVarOrDefault(recipe+":visualOrder81","")
    Variable savedIndex
    // Export copies can render only the requested composition range.
    if(cmpstr(recipe,XRD_PlotRoot()+":Export153")==0)
        visualOrder=StrVarOrDefault(recipe+":exportOrder154",visualOrder)
        n=ItemsInList(visualOrder)
        upper=XRD143_PlotUpper(recipe,n,spacing)
    endif
    for(i=0;i<n;i+=1)
        savedIndex=i
        if(ItemsInList(visualOrder)==n)
            savedIndex=str2num(StringFromList(i,visualOrder))
        endif
        folder=recipe+":Snapshot:Sample"+num2istr(savedIndex+1)
        Wave xx=$(folder+":tt"),yy=$(folder+":intensity")
        Duplicate/O yy,$(folder+":displayIntensity")
        Wave gy=$(folder+":displayIntensity")
        offset=(n-1-i)*spacing;gy=yy[p]+offset;trace="Measurement"+num2istr(savedIndex+1)
        if(i==0)
            XRD131_KeepPanelSize()
            Display/K=1/N=$win gy/TN=$trace vs xx as StrVarOrDefault(recipe+":displayName","XRD 比較図")
            SetWindow $win userdata(XRDGraphData)=recipe
            SetWindow $win userdata(XRDPlotRecipe)=recipe
            SetWindow $win userdata(XRDExperimentPlot)="1"
        else
            AppendToGraph/W=$win gy/TN=$trace vs xx
        endif
        ModifyGraph/W=$win rgb($trace)=(style[savedIndex][1],style[savedIndex][2],style[savedIndex][3],alpha),lsize($trace)=style[savedIndex][0]
        XRD_PlotSnapshotPhases(win,recipe,savedIndex,offset)
        TextBox/W=$win/C/N=$("Condition"+num2istr(savedIndex+1))/F=0/B=1/A=RT/X=2/Y=(XRD143_LabelY(i,n,spacing,lower,upper,offset)) "\\Z16"+XRD150_RecipeLabel(recipe,labels[savedIndex],i)
    endfor
    if(n==0)
        return -1
    endif
    XRD_GraphStyle(win,upper,1)
    ModifyGraph/W=$win width=NumVarOrDefault(recipe+":width",453.543307),height=NumVarOrDefault(recipe+":height",340.157480),gfSize=NumVarOrDefault(recipe+":font",24),margin(bottom)=max(58,2.4*NumVarOrDefault(recipe+":font",24)+4),lblMargin(bottom)=2,lblMargin(left)=4
    SetAxis/W=$win bottom NumVarOrDefault(recipe+":xMin",20),NumVarOrDefault(recipe+":xMax",70)
    SetAxis/W=$win left lower,upper
    SetWindow $win userdata(XRDFigureWidth)=num2str(NumVarOrDefault(recipe+":width",453.543307))
    SetWindow $win userdata(XRDFigureHeight)=num2str(NumVarOrDefault(recipe+":height",340.157480))
    SetWindow $win userdata(XRDFigureLegendFont)=num2str(NumVarOrDefault(recipe+":legendFont",24))
    XRD_PlotLegend(win)
    XRD_StampGraph(win)
    XRD_EnableFigureResize(win)
    SetWindow $win hook(XRDPlot)=XRD_PlotWindowHook
    Variable/G $(recipe+":paletteRevision")=NumVarOrDefault(XRD80_Styles()+":revision",0)
    XRD_PlotCaptureNative(recipe)
    XRD143_SyncOnOpen(recipe)
    DoWindow/F $win
    return 0
End

Function XRD_PlotCaptureNative(recipe)
    String recipe
    String win="XRDP_"+StrVarOrDefault(recipe+":plotUID","unknown")
    if(!WinType(win))
        return -1
    endif
    XRD145_ApplyMarkerOffset(win)
    DFREF old=GetDataFolderDFR()
    SetDataFolder root:
    String/G $(recipe+":nativeMacro")=WinRecreation(win,4)
    SetDataFolder old
    return 0
End

Function XRD_PlotRestoreNative(recipe,win)
    String recipe,win
    String script=StrVarOrDefault(recipe+":nativeMacro",""),line
    if(!strlen(script))
        return -1
    endif
    Variable i,k,created=0,error=0
    String/G $(recipe+":nativeReplayError")=""
    Variable/G $(recipe+":replaying")=1
    DFREF old=GetDataFolderDFR()
    SetDataFolder root:
    // Replay only locally generated Igor recreation commands, never imported text.
    // Complex third-party annotations may require reopening the saved .pxp itself.
    try
        for(i=0;i<ItemsInList(script,"\r");i+=1)
            line=TrimString(StringFromList(i,script,"\r"))
            if(!strlen(line) || strsearch(line,"Window ",0)==0 || strsearch(line,"EndMacro",0)==0 || strsearch(line,"PauseUpdate",0)==0 || strsearch(line,"Silent ",0)==0)
                continue
            endif
            // The recreation macro's local DFREF cannot survive separate Execute calls.
            // This function already saves and restores the caller's data folder.
            if(strsearch(line,"DFREF ",0)==0 || strsearch(line,"SetDataFolder fldrSav",0)==0)
                continue
            endif
            // Stored recreation scripts from older releases may use /K=0.
            // Keep manual graph edits while adopting the package close policy.
            if(!created && strsearch(line,"Display",0)==0)
                for(k=0;k<=4;k+=1)
                    line=ReplaceString("/K="+num2istr(k),line,"")
                endfor
                line="Display/K=1 "+line[7,inf]
            endif
            Execute/Q/Z line
            if(V_flag)
                error=1
                String/G $(recipe+":nativeReplayError")=line+" / error="+num2istr(V_flag)
                break
            endif
            if(!created && strsearch(line,"Display",0)==0)
                DoWindow/C $win
                created=1
            endif
        endfor
    catch
        error=GetRTError(1)
        String/G $(recipe+":nativeReplayError")=line+" / runtime="+num2istr(error)
    endtry
    SetDataFolder old
    if(error || !WinType(win))
        DoWindow/K $win
        Variable/G $(recipe+":replaying")=0
        return -1
    endif
    Variable/G $(recipe+":replaying")=0
    SetWindow $win hook(XRDPlot)=XRD_PlotWindowHook
    return 0
End

Function XRD_PlotWindowHook(info)
    STRUCT WMWinHookStruct &info
    if(info.eventCode==2)
        String recipe=GetUserData(info.winName,"","XRDPlotRecipe")
        if(strlen(recipe) && DataFolderExists(recipe) && !NumVarOrDefault(recipe+":replaying",0))
            XRD_PlotCaptureNative(recipe)
        endif
    endif
    return 0
End

Function XRD_PlotRefreshStyles()
    String wins=WinList("*",";","WIN:1"),win,traces,trace
    Variable i,j,index
    wins+="XRDWorkbench#Pattern;XRDWorkbench#SideCompare;"
    for(i=0;i<ItemsInList(wins);i+=1)
        win=StringFromList(i,wins)
        if(!WinType(win))
            continue
        endif
        traces=TraceNameList(win,";",1)
        for(j=0;j<ItemsInList(traces);j+=1)
            trace=StringFromList(j,traces);index=str2num(GetUserData(win,"","Ref_"+trace))
            if(numtype(index)==0 && index>0)
                XRD_ApplyPhaseStyle(win,trace,index)
            endif
        endfor
        // Legend text, axes, annotations and dimensions edited by the user stay intact.
        String recipe=GetUserData(win,"","XRDPlotRecipe")
        if(strlen(recipe) && DataFolderExists(recipe))
            Variable/G $(recipe+":paletteRevision")=NumVarOrDefault(XRD80_Styles()+":revision",0)
            XRD_PlotCaptureNative(recipe)
        endif
    endfor
    return 0
End

Function XRD80_RefreshPlotPalette(recipe,win)
    String recipe,win
    Variable revision=NumVarOrDefault(XRD80_Styles()+":revision",0),i,index
    if(NumVarOrDefault(recipe+":paletteRevision",0)>=revision)
        return 0
    endif
    String traces=TraceNameList(win,";",1),trace
    for(i=0;i<ItemsInList(traces);i+=1)
        trace=StringFromList(i,traces)
        index=str2num(GetUserData(win,"","Ref_"+trace))
        if(numtype(index)==0 && index>0)
            XRD_ApplyPhaseStyle(win,trace,index)
        endif
    endfor
    Variable/G $(recipe+":paletteRevision")=revision
    XRD_PlotCaptureNative(recipe)
    return 0
End

Function XRD80_MarkPlotsStale(path)
    String path
    String plots=XRD_PlotRoot()+":Plots",uid=XRD80_MeasurementUID(path),name,recipe,win
    Variable i=0,j
    do
        name=GetIndexedObjName(plots,4,i)
        if(!strlen(name))
            break
        endif
        recipe=plots+":"+name
        Wave/T/Z sources=$(recipe+":sourceUIDs")
        if(WaveExists(sources))
            for(j=0;j<numpnts(sources);j+=1)
                if(cmpstr(sources[j],uid)==0)
                    Variable/G $(recipe+":stale")=1
                    win="XRDP_"+StrVarOrDefault(recipe+":plotUID","")
                    if(WinType(win))
                        if(NumVarOrDefault(recipe+":autoSync143",0))
                            XRD143_QueueSync(recipe,j)
                        else
                            TextBox/W=$win/C/N=XRDNeedsUpdate/F=0/B=1/A=LT "\\Z12元の解析に変更あり：右クリックから同期できます"
                        endif
                    endif
                    break
                endif
            endfor
        endif
        i+=1
    while(1)
    return 0
End

// v1.2.9: readable graph aliases; stored scientific wave names stay unchanged.
Function/S XRD129_PhaseTraceName(folder,ref,prefix)
    String folder,prefix
    Variable ref
    String key=XRD_PhaseLabel(ref),serial=StrVarOrDefault(folder+":sampleNumber129","")
    Wave/T/Z keys=$(folder+":phaseKeys")
    Wave/Z refs=$(folder+":refIndex")
    Variable i
    if(WaveExists(keys) && WaveExists(refs))
        for(i=0;i<numpnts(refs);i+=1)
            if(refs[i]==ref && strlen(keys[i]))
                key=keys[i]
                break
            endif
        endfor
    endif
    if(!strlen(serial))
        String data=XRD80_ResolveMeasurement(StrVarOrDefault(folder+":sourceUID",""))
        serial=StrVarOrDefault(data+":sampleNumber",prefix)
    endif
    return "int_"+key+"_"+serial
End
