#pragma rtGlobals=3
#include ":xrd_v143_tests"

Function XRD145_MarkerDistance(win,trace)
    String win,trace
    String info=TraceInfo(win,trace,0)
    Variable xo,yo,mx,my
    sscanf StringByKey("offset(x)",info,"=",";"),"{%g,%g}",xo,yo
    sscanf StringByKey("muloffset(x)",info,"=",";"),"{%g,%g}",mx,my
    GetWindow $win psize
    Variable height=V_bottom-V_top
    GetAxis/W=$win/Q left
    if(strsearch(AxisInfo(win,"left"),"log(x)=1;",0)>=0)
        return log(my)/log(V_max/V_min)*height
    endif
    return yo/(V_max-V_min)*height
End

Function XRD145_RunTests(fixtures,output)
    String fixtures,output
    Variable/G root:XRDTestFailures=0
    XRD_Init()
    NewPath/O/Q XRDReferencePath,fixtures
    XRD_LoadReferenceFile("phase1.txt",1)
    Make/FREE/D/N=1001 xx=20+0.05*p,yy=8+80*exp(-((xx[p]-25)/0.15)^2)
    String path=XRD_Store(xx,yy,"synthetic145.xy")
    XRD_Manual(path,25)
    XRD143_TestAdopt(path,1,0)
    Wave sourceY=$(path+":Raw:intensity"),sourcePeaks=$(path+":Peaks:height"),assignments=$(path+":Assignments:refIndex")
    Variable rawCRC=WaveCRC(0,sourceY),peakCRC=WaveCRC(0,sourcePeaks),assignmentCRC=WaveCRC(0,assignments)
    XRD_PlotWorkspace()
    String ui=XRD_PlotRoot()+":UI"
    XRD_TestCheck(NumVarOrDefault(ui+":markerOffset145",-1)==6,"v145 new plot starts with a 6 pt marker offset")
    XRD_TestCheck(XRD145_SetDefault(9)==0 && XRD145_SetDefault(-1)<0 && XRD145_SetDefault(NaN)<0 && XRD145_SetDefault(73)<0,"v145 default validates finite distances from 0 to 72 pt")
    XRD143_LoadNewFigureDefaults()
    XRD_TestCheck(NumVarOrDefault(ui+":markerOffset145",-1)==9,"v145 new draft loads the Experiment default")
    Wave flags=$(ui+":flags")
    flags[0][0]=48
    String recipe=XRD_PlotSaveDraft("",warnIncomplete=0),win="XRDP_"+StrVarOrDefault(recipe+":plotUID","")
    XRD_PlotDrawRecipe(recipe,0)
    String trace=XRD143_PhaseTrace(win,TraceNameList(win,";",1),recipe+":Snapshot:Sample1",1)
    XRD_TestCheck(strlen(trace)>0 && abs(XRD145_MarkerDistance(win,trace)-9)<0.01,"v145 phase markers are displaced 9 physical points")
    Wave marker=TraceNameToWaveRef(win,trace)
    XRD_TestCheck(abs(marker[0]-sourcePeaks[0])<1e-10,"v145 marker wave retains the original peak height")
    Variable/G $(ui+":markerOffset145")=12
    XRD_TestCheck(XRD81_ApplyPlotLive(recipe)==0 && abs(XRD145_MarkerDistance(win,trace)-12)<0.01,"v145 plot setting updates an existing figure")
    XRD143_SetRange(win,-35,210)
    XRD_TestCheck(abs(XRD145_MarkerDistance(win,trace)-12)<0.01,"v145 intensity limits retain the requested physical distance")
    ModifyGraph/W=$win height=200
    XRD145_MarkerDeferred(win)
    XRD_TestCheck(abs(XRD145_MarkerDistance(win,trace)-12)<0.01,"v145 changing plot height retains the requested physical distance")
    Variable/G $(recipe+":markerOffset145")=0
    XRD145_ApplyMarkerOffset(win)
    XRD_TestCheck(abs(XRD145_MarkerDistance(win,trace))<1e-10,"v145 zero restores the original marker position")
    Variable/G $(recipe+":markerOffset145")=7.5
    ModifyGraph/W=$win log(left)=1
    SetAxis/W=$win left 1,1000
    XRD145_ApplyMarkerOffset(win)
    XRD_TestCheck(abs(XRD145_MarkerDistance(win,trace)-7.5)<0.01,"v145 logarithmic intensity retains the physical offset")
    ModifyGraph/W=$win log(left)=0
    SetAxis/W=$win left 180,-30
    XRD145_MarkerDeferred(win)
    XRD_TestCheck(abs(XRD145_MarkerDistance(win,trace)-7.5)<0.01,"v145 reversed intensity axis still moves markers upward")
    SetAxis/W=$win left -30,160
    TextBox/W=$win/C/N=Condition1 "Custom label"
    ModifyGraph/W=$win lsize(Measurement1)=2.5
    XRD143_SyncRecipe(recipe,"")
    XRD_TestCheck(abs(XRD145_MarkerDistance(win,trace)-7.5)<0.01 && strsearch(AnnotationInfo(win,"Condition1",1),"Custom label",0)>=0 && strsearch(TraceInfo(win,"Measurement1",0),"lSize(x)=2.5;",0)>=0,"v145 synchronization retains marker offset and native edits")
    XRD_PlotCaptureNative(recipe)
    DoWindow/K $win
    XRD_PlotDrawRecipe(recipe,1)
    XRD_TestCheck(abs(XRD145_MarkerDistance(win,trace)-7.5)<0.01,"v145 native recreation retains the physical offset")
    XRD_TestCheck(WaveCRC(0,sourceY)==rawCRC && WaveCRC(0,sourcePeaks)==peakCRC && WaveCRC(0,assignments)==assignmentCRC,"v145 source intensity peaks and assignments remain identical")
    KillVariables $(recipe+":markerOffset145")
    XRD_PlotLoadRecipe(recipe)
    XRD_TestCheck(NumVarOrDefault(ui+":markerOffset145",-1)==0,"v145 older saved plots load with a zero offset")
    Variable/G $(ui+":markerOffset145")=7.5
    XRD81_ApplyPlotLive(recipe)
    String/G root:XRD145Recipe=recipe
    SavePICT/O/E=-5/WIN=$win as output+"markers145.png"
    SaveExperiment/C/F={1,"",0} as output+"test145.pxp"
    CtrlNamedBackground XRDAutoSave,stop
    Print "V145 FAILURES",NumVarOrDefault("root:XRDTestFailures",-1)
End

Function XRD145_TestReopen()
    Variable/G root:XRDTestFailures=0
    SVAR recipe=root:XRD145Recipe
    String win="XRDP_"+StrVarOrDefault(recipe+":plotUID","")
    XRD_TestCheck(NumVarOrDefault(XRD143_FigureDefaults()+":markerOffset145",-1)==9,"v145 Experiment default survives a process restart")
    XRD_PlotDrawRecipe(recipe,1)
    String trace=XRD143_PhaseTrace(win,TraceNameList(win,";",1),recipe+":Snapshot:Sample1",1)
    XRD_TestCheck(NumVarOrDefault(recipe+":markerOffset145",-1)==7.5 && abs(XRD145_MarkerDistance(win,trace)-7.5)<0.01,"v145 figure distance survives a process restart")
    Print "V145 REOPEN FAILURES",NumVarOrDefault("root:XRDTestFailures",-1)
End

Function XRD145_TestQueuedResize()
    SVAR recipe=root:XRD145Recipe
    String win="XRDP_"+StrVarOrDefault(recipe+":plotUID","")
    XRD_PlotDrawRecipe(recipe,1)
    ModifyGraph/W=$win height=270
    DoUpdate/W=$win
    Execute/P/Q "XRD145_CompleteQueuedResize()"
End

Function XRD145_CompleteQueuedResize()
    SVAR recipe=root:XRD145Recipe
    String win="XRDP_"+StrVarOrDefault(recipe+":plotUID","")
    String trace=XRD143_PhaseTrace(win,TraceNameList(win,";",1),recipe+":Snapshot:Sample1",1)
    XRD_TestCheck(abs(XRD145_MarkerDistance(win,trace)-7.5)<0.01,"v145 normal graph callbacks preserve the point distance after resizing")
    Print "UPDATE_SAVED_RTE",GetRTError(1)
    NVAR capture=root:testCapture
    String result=CaptureHistory(capture,1),log=StrVarOrDefault("root:XRD130NativeLog","")
    Variable fd
    Open fd as log
    fprintf fd,"%s",result
    Close fd
    Execute/P "Quit/N"
End
