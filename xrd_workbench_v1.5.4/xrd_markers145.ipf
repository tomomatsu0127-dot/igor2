#pragma rtGlobals=3

Function XRD145_ValidOffset(points)
    Variable points
    return numtype(points)==0 && points>=0 && points<=72
End

Function XRD145_SetDefault(points)
    Variable points
    if(!XRD145_ValidOffset(points))
        return -1
    endif
    Variable/G $(XRD143_FigureDefaults()+":markerOffset145")=points
    return 0
End

Function XRD145_DefaultUI()
    Variable points=NumVarOrDefault(XRD143_FigureDefaults()+":markerOffset145",6)
    Prompt points,"曲線から上への最小距離 (pt、0で頂点上)"
    DoPrompt "新しい図のマーカー位置の初期値",points
    if(V_flag)
        return 0
    endif
    if(XRD145_SetDefault(points)<0)
        XRD124_Alert(0,"マーカーオフセットは0～72 ptで入力してください。")
        return -1
    endif
    return 0
End

Function XRD145_DefaultButton(ba) : ButtonControl
    STRUCT WMButtonAction &ba
    if(ba.eventCode==2)
        if(XRD145_SetDefault(NumVarOrDefault(XRD_PlotRoot()+":UI:markerOffset145",6))<0)
            XRD124_Alert(0,"マーカーオフセットは0～72 ptで入力してください。")
        endif
    endif
    return 0
End

// Marker extent plus a visible safety gap, measured in graph points.
Function XRD154_MarkerClearance(points,size,forceClearance)
    Variable points,size,forceClearance
    // Explicit zero retains the legacy apex position in the interactive graph.
    // Exports always use clearance, even for recipes saved before offsets existed.
    if(!forceClearance && points==0)
        return 0
    endif
    return min(72,max(points,1.2*size+2))
End

Function XRD154_TraceClearance(win,trace,points,large,isExport)
    String win,trace
    Variable points,large,isExport
    Variable index=str2num(GetUserData(win,"","Ref_"+trace)),size=5
    if(numtype(index)==0 && index>0)
        size=XRD81_MarkerSize(XRD_StyleIndex(index))
    endif
    size=XRD154_ExportMarkerSize(size,large)
    return XRD154_MarkerClearance(points,size,isExport)
End

Function XRD145_ApplyMarkerOffset(win)
    String win
    String recipe=GetUserData(win,"","XRDPlotRecipe")
    Variable isExport=cmpstr(recipe,XRD_PlotRoot()+":Export153")==0
    if(WinType(win)!=1 || !strlen(recipe) || (!isExport && strsearch(recipe,XRD_PlotRoot()+":Plots:",0)!=0) || !DataFolderExists(recipe))
        return 0
    endif
    if(cmpstr(GetUserData(win,"","XRDMarkerBusy145"),"1")==0)
        return 0
    endif
    // Absence in an older recipe retains its original display and native edits.
    NVAR/Z points=$(recipe+":markerOffset145")
    if(!NVAR_Exists(points) || !XRD145_ValidOffset(points))
        return 0
    endif
    SetWindow $win userdata(XRDMarkerBusy145)="1"
    Variable error=0,aborted=0
    try
        DoUpdate/W=$win
        GetWindow $win psize
        Variable height=V_bottom-V_top
        GetAxis/W=$win/Q left
        Variable low=V_min,high=V_max,delta,factor,clearance,i
        Variable logarithmic=strsearch(AxisInfo(win,"left"),"log(x)=1;",0)>=0
        Variable large=isExport && NumVarOrDefault(recipe+":exportLarge154",0)
        String traces=TraceNameList(win,";",1),trace,signature=num2str(points)+"|"+XRD_ExactNumber(low)+"|"+XRD_ExactNumber(high)+"|"+XRD_ExactNumber(height)+"|"+num2istr(logarithmic)+"|"+traces
        // Include effective per-trace clearance in the cache key so a style
        // change immediately triggers placement recalculation.
        for(i=0;i<ItemsInList(traces);i+=1)
            trace=StringFromList(i,traces)
            if(strlen(GetUserData(win,"","XRDPhaseSnapshot129_"+trace)))
                signature+="|"+XRD_ExactNumber(XRD154_TraceClearance(win,trace,points,large,isExport))
            endif
        endfor
        if(cmpstr(GetUserData(win,"","XRDMarkerGeometry145"),signature)!=0)
            for(i=0;i<ItemsInList(traces);i+=1)
                trace=StringFromList(i,traces)
                if(strlen(GetUserData(win,"","XRDPhaseSnapshot129_"+trace)))
                    clearance=XRD154_TraceClearance(win,trace,points,large,isExport)
                    delta=clearance*(high-low)/max(1,height)
                    factor=0
                    if(logarithmic && low>0 && high>0)
                        factor=10^(clearance*log(high/low)/max(1,height))
                        delta=0
                    endif
                    ModifyGraph/W=$win offset($trace)={0,delta},muloffset($trace)={0,factor}
                endif
            endfor
            SetWindow $win userdata(XRDMarkerGeometry145)=signature
        endif
        if(!isExport)
            SetWindow $win hook(XRDMarker145)=XRD145_MarkerHook
        endif
    catch
        aborted=(V_AbortCode!=-4)
        error=GetRTError(1)
    endtry
    SetWindow $win userdata(XRDMarkerBusy145)="0"
    AbortOnValue isExport && aborted,15401
    return -error
End

Function XRD145_MarkerHook(s)
    STRUCT WMWinHookStruct &s
    if(s.eventCode==0)
        SetWindow $(s.winName) userdata(XRDMarkerPending145)="0"
    endif
    if((s.eventCode==0 || s.eventCode==6 || s.eventCode==8) && cmpstr(GetUserData(s.winName,"","XRDMarkerBusy145"),"1")!=0 && cmpstr(GetUserData(s.winName,"","XRDMarkerPending145"),"1")!=0)
        SetWindow $(s.winName) userdata(XRDMarkerPending145)="1"
        Execute/P/Q "XRD145_MarkerDeferred("+num2char(34)+s.winName+num2char(34)+")"
    endif
    return 0
End

Function XRD145_MarkerDeferred(win)
    String win
    if(WinType(win)!=1)
        return 0
    endif
    SetWindow $win userdata(XRDMarkerPending145)="0"
    return XRD145_ApplyMarkerOffset(win)
End
