#pragma rtGlobals=3
// v1.5.3: composition selection/order and multi-size PNG export.
// All operations act on the plotting draft or a temporary copy of a saved figure.
Function XRD153_ExportDefaults()
    String ui=XRD_PlotRoot()+":UI"
    SVAR/Z folder=$(ui+":cloudFolder153")
    if(!SVAR_Exists(folder))
        String/G $(ui+":cloudFolder153")=""
    endif
    XRD_EnsureNumeric(ui+":cloud153",1)
    return 0
End

Function XRD153_Composition(label)
    String label
    String val=""
    label=ReplaceString("−",TrimString(label),"-")
    SplitString/E="^(?:[xX][ \\t]*=[ \\t]*)?([+-]?(?:[0-9]+(?:[.][0-9]*)?|[.][0-9]+)(?:[eE][+-]?[0-9]+)?)$" label,val
    if(V_flag!=1)
        return NaN
    endif
    return str2num(val)
End

Function XRD153_SortDraft(direction)
    Variable direction
    String ui=XRD_PlotRoot()+":UI"
    Wave/T paths=$(ui+":paths"),labels=$(ui+":labels"),table=$(ui+":table")
    Wave flags=$(ui+":flags"),style=$(ui+":lineStyle")
    Variable n=numpnts(paths),i,j,k,nSelected=0,a,b,temp
    String txt
    Make/FREE/D/N=(n) slots,values
    for(i=0;i<n;i+=1)
        if(flags[i][0]&16)
            temp=XRD153_Composition(XRD150_AutoLabel(paths[i]))
            if(numtype(temp))
                temp=XRD153_Composition(labels[i])
            endif
            if(numtype(temp)==0)
                slots[nSelected]=i;values[nSelected]=temp;nSelected+=1
            endif
        endif
    endfor
    // Stable insertion sort: unknown compositions and unchecked rows stay put.
    for(i=1;i<nSelected;i+=1)
        for(j=i;j>0;j-=1)
            if(direction*values[j-1]<=direction*values[j])
                break
            endif
            a=slots[j-1];b=slots[j]
            temp=values[j-1];values[j-1]=values[j];values[j]=temp
            txt=paths[a];paths[a]=paths[b];paths[b]=txt
            txt=labels[a];labels[a]=labels[b];labels[b]=txt
            for(k=0;k<4;k+=1)
                txt=table[a][k];table[a][k]=table[b][k];table[b][k]=txt
                temp=flags[a][k];flags[a][k]=flags[b][k];flags[b][k]=temp
                temp=style[a][k];style[a][k]=style[b][k];style[b][k]=temp
            endfor
        endfor
    endfor
    Variable/G $(ui+":row")=-1
    String/G $(ui+":draftLabel")=""
    XRD110_PlotTrees()
    return nSelected
End

Function XRD153_PlotButton(ba) : ButtonControl
    STRUCT WMButtonAction &ba
    if(ba.eventCode!=2)
        return 0
    endif
    String ui=XRD_PlotRoot()+":UI",project=StrVarOrDefault(ui+":project153",XRD_Project())
    Wave/T paths=$(ui+":paths")
    Wave flags=$(ui+":flags")
    Variable i
    strswitch(ba.ctrlName)
        case "addProject153":
            if(!DataFolderExists(project))
                DoAlert 0,"左の一覧からプロジェクトを選択してください。"
                break
            endif
            for(i=0;i<numpnts(paths);i+=1)
                if(cmpstr(XRD_PlotOwner(paths[i]),project)==0)
                    flags[i][0]=48
                endif
            endfor
            XRD110_PlotTrees()
            XRD81_QueuePlotLive()
            break
        case "clear153":
            flags[][0]=32
            Variable/G $(ui+":row")=-1
            String/G $(ui+":draftLabel")=""
            XRD110_PlotTrees()
            // An empty draft must never erase the previous saved figure.
            break
        case "ascending153":
            XRD153_SortDraft(1)
            XRD81_QueuePlotLive()
            break
        case "descending153":
            XRD153_SortDraft(-1)
            XRD81_QueuePlotLive()
            break
        case "cloudFolder153":
            XRD153_ChooseFolder()
            break
        case "cloudExport153":
            String recipe=StrVarOrDefault(ui+":recipe","")
            if(!strlen(recipe))
                DoAlert 0,"先に図を作成してください。"
            else
                XRD153_ExportSet(recipe)
            endif
            break
    endswitch
    return 0
End

Function XRD153_ChooseFolder()
    XRD153_ExportDefaults()
    String ui=XRD_PlotRoot()+":UI"
    NewPath/O/Q/Z/M="マイドライブの Igor作成グラフ フォルダを選択" XRDCloud153
    if(V_flag)
        return -1
    endif
    PathInfo XRDCloud153
    if(!V_flag)
        return -1
    endif
    String/G $(ui+":cloudFolder153")=S_path
    Variable/G $(ui+":cloud153")=1
    return 0
End

Function XRD153_ResolveFolder()
    XRD153_ExportDefaults()
    String ui=XRD_PlotRoot()+":UI",folder=StrVarOrDefault(ui+":cloudFolder153","")
    if(strlen(folder))
        NewPath/O/Q/Z XRDCloud153,folder
        if(!V_flag)
            return 0
        endif
    endif
    // Try the usual Google Drive for desktop mount. No directory is created here.
    NewPath/O/Q/Z XRDCloud153,"G:マイドライブ:Igor作成グラフ:"
    if(V_flag)
        NewPath/O/Q/Z XRDCloud153,"G:My Drive:Igor作成グラフ:"
    endif
    if(!V_flag)
        PathInfo XRDCloud153
        String/G $(ui+":cloudFolder153")=S_path
        return 0
    endif
    return XRD153_ChooseFolder()
End

Function XRD153_AutoExport(recipe)
    String recipe
    XRD153_ExportDefaults()
    if(NumVarOrDefault(XRD_PlotRoot()+":UI:cloud153",0))
        return XRD153_ExportSet(recipe)
    endif
    return 0
End

Function XRD153_ExportSet(recipe)
    String recipe
    if(!DataFolderExists(recipe) || XRD153_ResolveFolder()!=0)
        Print "XRD: 自動保存先が未指定です。図自体は保存されています。"
        return -1
    endif
    PathInfo XRDCloud153
    String base=S_path,stem=StrVarOrDefault(recipe+":displayName","XRD"),folder,tag
    String invalid="\\/:*?"+num2char(34)+"<>|"
    Variable j,i,err=0,n=0,attempt
    for(j=0;j<strlen(invalid);j+=1)
        stem=ReplaceString(invalid[j,j],stem,"_")
    endfor
    stem=TrimString(stem)
    if(!strlen(stem))
        stem="XRD"
    endif
    // Each explicit export gets a new folder, never overwrites previous results.
    stem=stem[0,79]+"_"+StrVarOrDefault(recipe+":plotUID","Plot")+"_"+num2istr(DateTime)
    for(attempt=0;attempt<100;attempt+=1)
        folder=base+stem+"_"+num2istr(attempt)+":"
        NewPath/O/Q/Z XRDSet153,folder
        if(V_flag)
            break
        endif
    endfor
    if(attempt==100)
        return -1
    endif
    NewPath/C/O/Q/Z XRDSet153,folder
    if(V_flag)
        DoAlert 0,"保存フォルダを作成できませんでした。"
        return -1
    endif
    String temp=XRD_PlotRoot()+":Export153",win="XRDP_Export153",source="XRDP_"+StrVarOrDefault(recipe+":plotUID","")
    if(DataFolderExists(temp) || WinType(win))
        DoAlert 0,"別の画像出力処理が残っています。再起動後に再試行してください。"
        return -1
    endif
    DuplicateDataFolder $recipe,$temp
    String/G $(temp+":plotUID")="Export153"
    Variable/G $(temp+":autoSync143")=0
    Variable/G $(temp+":legendSeparate")=1
    String names="01_square;02_portrait_3x4;03_landscape_4x3;04_slide_3columns"
    Make/FREE/D/N=4 widths={480,420,560,330},heights={480,560,420,550}
    try
        for(i=0;i<4;i+=1)
            Variable/G $(temp+":width")=widths[i],$(temp+":height")=heights[i]
            if(XRD_PlotDrawRecipe(temp,0)!=0)
                err=1
                break
            endif
            DoUpdate/W=$win
            GetWindow $win gsize
            Variable fullW=V_right-V_left,fullH=V_bottom-V_top
            GetWindow $win psize
            Variable marginW=fullW-(V_right-V_left),marginH=fullH-(V_bottom-V_top)
            ModifyGraph/W=$win width=max(150,widths[i]-marginW),height=max(150,heights[i]-marginH)
            DoUpdate/W=$win
            XRD145_ApplyMarkerOffset(win)
            tag=StringFromList(i,names)+".png"
            SavePICT/O/Z/E=-5/RES=300/WIN=$win/P=XRDSet153 as tag
            if(V_flag)
                err=1
                break
            endif
            n+=1
            if(i==0 && WinType(win+"_Legend"))
                SavePICT/O/Z/E=-5/RES=300/WIN=$(win+"_Legend")/P=XRDSet153 as "05_legend.png"
                if(V_flag)
                    err=1
                    break
                endif
            endif
            DoWindow/K $(win+"_Legend")
        endfor
    catch
        err=GetRTError(1)
    endtry
    DoWindow/K $(win+"_Legend")
    DoWindow/K $win
    KillDataFolder/Z $temp
    if(WinType(source))
        DoWindow/F $source
    endif
    if(err || n!=4)
        DoAlert 0,"一部のPNG出力に失敗しました。元の図・解析データは変更していません。"
        return -1
    endif
    Print "XRD: 4サイズのPNGを保存しました: "+folder
    return 0
End
