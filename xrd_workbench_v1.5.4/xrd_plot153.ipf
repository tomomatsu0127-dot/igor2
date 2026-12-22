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

// Accept numeric-only, plain x=, and previously formatted Igor composition labels.
Function/S XRD154_CompositionText(label)
    String label
    String val=""
    label=ReplaceString("\\f02",label,"")
    label=ReplaceString("\\f00",label,"")
    label=ReplaceString("−",ReplaceString("－",TrimString(label),"-"),"-")
    SplitString/E="^(?:[0-9]+[ \\t]*/[ \\t]*)?(?:(?:[xX][ \\t]*)?=[ \\t]*)?([+-]?[ \\t]*(?:[0-9]+(?:[.][0-9]*)?|[.][0-9]+)(?:[eE][+-]?[0-9]+)?)$" label,val
    if(V_flag!=1)
        return ""
    endif
    return ReplaceString(" ",ReplaceString(num2char(9),val,""),"")
End

Function XRD153_Composition(label)
    String label
    String val=XRD154_CompositionText(label)
    if(!strlen(val))
        return NaN
    endif
    return str2num(val)
End

// Use a numeric saved label when present, otherwise resolve the measurement's
// composition from its stable UID. Never infer composition from a sample number.
Function/S XRD154_ExportSampleLabel(recipe,index)
    String recipe
    Variable index
    Wave/T/Z labels=$(recipe+":sourceLabels"),uids=$(recipe+":sourceUIDs")
    if(!WaveExists(labels) || index<0 || index>=numpnts(labels))
        return ""
    endif
    String label=XRD154_CompositionText(labels[index]),path
    if(strlen(label))
        return label
    endif
    if(WaveExists(uids) && index<numpnts(uids))
        path=XRD80_ResolveMeasurement(uids[index])
        if(strlen(path) && DataFolderExists(path))
            label=XRD154_CompositionText(StrVarOrDefault(path+":composition",""))
            if(!strlen(label))
                label=XRD154_CompositionText(StrVarOrDefault(path+":conditionLabel",""))
            endif
        endif
    endif
    return label
End

// Only render samples with confirmed compositions within the requested range.
// Original snapshot data and visual order remain intact.
Function/S XRD154_ExportOrder(recipe)
    String recipe
    Wave/T/Z labels=$(recipe+":sourceLabels")
    if(!WaveExists(labels))
        return ""
    endif
    String oldOrder=StrVarOrDefault(recipe+":visualOrder81",""),order="",token
    Variable n=numpnts(labels),i,index,x
    for(i=0;i<n;i+=1)
        index=i
        if(ItemsInList(oldOrder)==n)
            index=str2num(StringFromList(i,oldOrder))
        endif
        if(numtype(index) || index<0 || index>=n || index!=round(index))
            continue
        endif
        x=XRD153_Composition(XRD154_ExportSampleLabel(recipe,index))
        if(numtype(x)!=0 || x< -0.1000001 || x>0.4000001)
            continue
        endif
        token=num2istr(index)
        if(WhichListItem(token,order)<0)
            order+=token+";"
        endif
    endfor
    return order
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
        case "cloudExportAll154":
            XRD154_ExportAll()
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

// v1.5.4: graph markers only, not peak lists or shared palette values.
Function XRD154_ExportMarkerSize(size,large)
    Variable size,large
    return min(20,max(1,size)*SelectNumber(large,1,1.5))
End

Function XRD154_ApplyExportMarkers(source,target,large)
    String source,target
    Variable large
    if(WinType(target)!=1)
        return 0
    endif
    String traces=TraceNameList(target,";",1),trace
    Variable i,index,size
    for(i=0;i<ItemsInList(traces);i+=1)
        trace=StringFromList(i,traces)
        index=str2num(GetUserData(source,"","Ref_"+trace))
        if(numtype(index)==0 && index>0)
            size=XRD81_MarkerSize(XRD_StyleIndex(index))
            ModifyGraph/W=$target msize($trace)=XRD154_ExportMarkerSize(size,large)
        endif
    endfor
    return 0
End

// Fit the embedded legend against the requested total canvas, not just the plot rectangle.
// Prefer the recipe's legend font and column count. Only the temporary recipe is changed.
Function XRD154_FitExportLegend(win,recipe,w,h)
    String win,recipe
    Variable w,h
    String keys="",traces=""
    Variable n=XRD110_LegendItems(win,keys,traces),cols,font,preferred,rows,c,j,index,total,colWidth,best,dist
    if(!n)
        return 0
    endif
    preferred=max(1,min(min(4,n),NumVarOrDefault(recipe+":legendColumns",2)))
    font=max(8,round(NumVarOrDefault(recipe+":legendFont",24)))
    for(font=font;font>=8;font-=1)
        best=0;dist=inf
        for(cols=1;cols<=min(4,n);cols+=1)
            rows=ceil(n/cols);total=0
            for(c=0;c<cols;c+=1)
                colWidth=0
                for(j=0;j<rows;j+=1)
                    index=c*rows+j
                    if(index<n)
                        colWidth=max(colWidth,XRD110_LegendWidth(StringFromList(index,keys),font))
                    endif
                endfor
                total+=colWidth+font
            endfor
            if(total-font<=w-16 && rows*font*1.5+18<=h-138 && abs(cols-preferred)<dist)
                best=cols;dist=abs(cols-preferred)
            endif
        endfor
        if(best)
            Variable/G $(recipe+":legendColumns")=best,$(recipe+":legendFont")=font
            XRD110_RenderLegend(win)
            return 0
        endif
    endfor
    // Too many/long labels to fit even at 8 pt; report instead of silently cropping.
    return -1
End

Function XRD154_ExportCanvas(win,w,h)
    String win
    Variable w,h
    Variable pass,fullW,fullH,plotW,plotH
    for(pass=0;pass<2;pass+=1)
        DoUpdate/W=$win
        GetWindow $win gsize
        fullW=V_right-V_left;fullH=V_bottom-V_top
        GetWindow $win psize
        plotW=V_right-V_left;plotH=V_bottom-V_top
        if(plotW+w-fullW<80 || plotH+h-fullH<80)
            return -1
        endif
        ModifyGraph/W=$win width=(plotW+w-fullW),height=(plotH+h-fullH)
    endfor
    DoUpdate/W=$win
    return 0
End

Function XRD153_ExportSet(recipe,[quiet])
    String recipe
    Variable quiet
    if(ParamIsDefault(quiet))
        quiet=0
    endif
    if(!DataFolderExists(recipe) || XRD153_ResolveFolder()!=0)
        Print "XRD: 自動保存先が未指定です。図自体は保存されています。"
        return -1
    endif
    String exportOrder=XRD154_ExportOrder(recipe)
    if(!ItemsInList(exportOrder))
        Print "XRD: no samples in requested composition range; skipped."
        return 1
    endif
    PathInfo XRDCloud153
    String base=S_path,stem=StrVarOrDefault(recipe+":displayName","XRD"),folder,tag
    String invalid="\\/:*?"+num2char(34)+"<>|"
    Variable j,i,err=0,n=0,attempt,large,withLegend,legendCount=0,hasPhases=0,aborted=0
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
        Print "XRD: 保存フォルダを作成できませんでした。"
        if(!quiet)
            DoAlert 0,"保存フォルダを作成できませんでした。"
        endif
        return -1
    endif
    String temp=XRD_PlotRoot()+":Export153",win="XRDP_Export153",source="XRDP_"+StrVarOrDefault(recipe+":plotUID","")
    if(DataFolderExists(temp) || WinType(win))
        Print "XRD: 別の画像出力処理が残っています。再起動後に再試行してください。"
        if(!quiet)
            DoAlert 0,"別の画像出力処理が残っています。再起動後に再試行してください。"
        endif
        return -1
    endif
    DuplicateDataFolder $recipe,$temp
    String/G $(temp+":plotUID")="Export153"
    Variable/G $(temp+":autoSync143")=0
    Variable/G $(temp+":compactLabels150")=1
    String/G $(temp+":exportOrder154")=exportOrder
    Wave/T exportLabels=$(temp+":sourceLabels")
    for(j=0;j<numpnts(exportLabels);j+=1)
        exportLabels[j]=XRD154_ExportSampleLabel(recipe,j)
    endfor
    Variable baseOffset=NumVarOrDefault(recipe+":markerOffset145",6),baseFont=NumVarOrDefault(recipe+":legendFont",24),baseColumns=NumVarOrDefault(recipe+":legendColumns",2)
    String names="01_square;02_portrait_3x4;03_landscape_4x3;04_slide_3columns",variant,legendTag,markerTag,legendWin=win+"_Legend"
    Make/FREE/D/N=4 widths={480,420,560,330},heights={480,560,420,550}
    try
        for(large=0;large<2 && !err;large+=1)
            markerTag=SelectString(large,"normal","large_markers")
            for(i=0;i<4 && !err;i+=1)
                for(withLegend=0;withLegend<2 && !err;withLegend+=1)
                    DoWindow/K $legendWin
                    Variable/G $(temp+":legendSeparate")=1-withLegend
                    Variable/G $(temp+":legendColumns")=baseColumns,$(temp+":legendFont")=baseFont
                    Variable/G $(temp+":width")=widths[i],$(temp+":height")=heights[i]
                    // Always supply an offset in export copies, including legacy recipes.
                    Variable/G $(temp+":markerOffset145")=min(72,max(0,baseOffset)*SelectNumber(large,1,1.5))
                    Variable/G $(temp+":exportLarge154")=large
                    if(XRD_PlotDrawRecipe(temp,0)!=0)
                        err=1
                        break
                    endif
                    if(withLegend && XRD154_FitExportLegend(win,temp,widths[i],heights[i])!=0)
                        err=1
                        break
                    endif
                    XRD154_ApplyExportMarkers(win,win,large)
                    if(XRD154_ExportCanvas(win,widths[i],heights[i])!=0)
                        err=1
                        break
                    endif
                    XRD145_ApplyMarkerOffset(win)
                    variant=SelectString(withLegend,"no_legend","with_legend")
                    tag=StringFromList(i,names)+"_"+markerTag+"_"+variant+".png"
                    SavePICT/O/Z/E=-5/RES=300/WIN=$win/P=XRDSet153 as tag
                    if(V_flag)
                        err=1
                        break
                    endif
                    n+=1
                    if(i==0 && !withLegend && WinType(legendWin))
                        hasPhases=1
                        XRD154_ApplyExportMarkers(win,legendWin,large)
                        DoUpdate/W=$legendWin
                        legendTag="05_legend_"+markerTag+".png"
                        SavePICT/O/Z/E=-5/RES=300/WIN=$legendWin/P=XRDSet153 as legendTag
                        if(V_flag)
                            err=1
                            break
                        endif
                        legendCount+=1
                    endif
                    DoWindow/K $legendWin
                endfor
            endfor
        endfor
    catch
        // User abort is not a failed figure: stop the outer batch as well.
        aborted=(V_AbortCode!=-4)
        err=GetRTError(1)
    endtry
    DoWindow/K $(win+"_Legend")
    DoWindow/K $win
    KillDataFolder/Z $temp
    if(WinType(source))
        DoWindow/F $source
    endif
    if(aborted)
        Print "XRD: export canceled by user."
        return -2
    endif
    if(err || n!=16 || (hasPhases && legendCount!=2))
        Print "XRD: PNG出力が途中で終了しました。書き出したファイルをご確認ください。凡例が多い場合は図の凡例設定を調整してください。"
        if(!quiet)
            DoAlert 0,"PNG出力が途中で終了しました。書き出したファイルをご確認ください。凡例が多い場合は図の凡例設定を調整してください。"
        endif
        return -1
    endif
    if(!hasPhases)
        Print "XRD: 同定相のない図なので凡例単体は出力されません。"
    endif
    Print "XRD: "+num2istr(n)+"種類の図＋"+num2istr(legendCount)+"種類の凡例をPNG保存しました: "+folder
    return 0
End

// Export only saved, independent figure recipes, including closed graphs.
// Snapshot their names first so temporary export folders cannot enter enumeration.
Function XRD154_ExportAll([quiet])
    Variable quiet
    if(ParamIsDefault(quiet))
        quiet=0
    endif
    String plots=XRD_PlotRoot()+":Plots",name,recipe,names="",failed="",front=WinName(0,1)
    Variable i=0,ok=0,err=0,skipped=0,status,canceled=0
    do
        name=GetIndexedObjName(plots,4,i)
        if(!strlen(name))
            break
        endif
        names+=name+";"
        i+=1
    while(1)
    if(!ItemsInList(names))
        Print "XRD: 保存済みの図はありません。"
        return 0
    endif
    if(XRD153_ResolveFolder()!=0)
        return -1
    endif
    for(i=0;i<ItemsInList(names);i+=1)
        name=StringFromList(i,names)
        recipe=plots+":"+name
        Print "XRD: 一括出力 "+num2istr(i+1)+"/"+num2istr(ItemsInList(names))+" "+StrVarOrDefault(recipe+":displayName",name)
        status=XRD153_ExportSet(recipe,quiet=1)
        if(status==0)
            ok+=1
        elseif(status==1)
            skipped+=1
        elseif(status==-2)
            canceled=1
            break
        else
            err+=1
            failed+=StrVarOrDefault(recipe+":displayName",name)+";"
        endif
    endfor
    if(strlen(front) && WinType(front))
        DoWindow/F $front
    endif
    String result="一括出力：成功 "+num2istr(ok)+" / "+num2istr(ItemsInList(names))+"、対象外 "+num2istr(skipped)+"、失敗 "+num2istr(err)
    if(canceled)
        result+=" / canceled"
    endif
    Print "XRD: "+result
    if(err)
        Print "XRD: 未完了の図："+failed
    endif
    if(!quiet)
        DoAlert 0,result+SelectString(err>0,"","。詳細は履歴を確認してください。")
    endif
    if(canceled)
        return -2
    endif
    return -err
End
