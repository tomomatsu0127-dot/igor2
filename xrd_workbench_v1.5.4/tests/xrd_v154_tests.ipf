#pragma rtGlobals=3
#include ":xrd_v143_tests"

Function XRD154_RunTests(fixtures,output)
    String fixtures,output
    Variable/G root:XRDTestFailures=0
    XRD_Init()
    CtrlNamedBackground XRDAutoSave,stop
    NewPath/O/Q XRDReferencePath,fixtures
    XRD_LoadReferenceFile("phase1.txt",1)
    XRD_LoadReferenceFile("phase2.txt",2)
    Make/FREE/D/N=501 xx=20+0.1*p,yy=8+80*exp(-((xx[p]-25)/0.25)^2)
    String path=XRD_Store(xx,yy,"synthetic154.xy")
    String/G $(path+":composition")="x=0.2"
    XRD_Manual(path,25)
    XRD143_TestAdopt(path,1,0)
    Variable row=XRD_StyleIndex(1)
    XRD_TestCheck(XRD81_MarkerSize(row)==5,"new default is 5")
    XRD81_SetMarkerSize(row,3)
    XRD_TestCheck(XRD81_MarkerSize(row)==3,"explicit custom 3 after migration is retained")
    XRD81_SetMarkerSize(row,5)
    XRD_TestCheck(XRD154_ExportMarkerSize(5,0)==5 && XRD154_ExportMarkerSize(5,1)==7.5 && XRD154_ExportMarkerSize(18,1)==20,"export marker size scaling and cap")
    XRD_TestCheck(XRD154_MarkerClearance(6,5,1)==8 && XRD154_MarkerClearance(9,7.5,1)==11,"marker clearance follows normal and large marker size")
    XRD_TestCheck(XRD154_MarkerClearance(0,5,0)==0 && XRD154_MarkerClearance(0,5,1)==8,"manual apex and legacy export clearance")
    XRD_TestCheck(XRD153_Composition("057 / x=0.4")==0.4 && XRD153_Composition("=0.2")==0.2 && XRD153_Composition("\\f02x\\f00 = -0.1")==-0.1,"legacy composition label formats")
    XRD_TestCheck(cmpstr(XRD150_RankLabel("0",0),"\\f02x\\f00 = 0")==0 && cmpstr(XRD150_RankLabel("057 / x=0.4",1),"0.4")==0,"compact labels with numeric top and serial-prefixed latter entries")
    NewDataFolder/O root:XRD154OrderTest
    Make/O/T/N=5 root:XRD154OrderTest:sourceLabels={"x=0.5","0.4","x=-0.1","x=0","seto"}
    String/G root:XRD154OrderTest:visualOrder81="2;0;1;3;4;"
    XRD_TestCheck(cmpstr(XRD154_ExportOrder("root:XRD154OrderTest"),"2;1;3;")==0,"export omits 0.5 and unconfirmed composition; retains order")
    KillDataFolder/Z root:XRD154OrderTest
    Wave data=$(path+":Raw:intensity"),refs=$(path+":Assignments:refIndex")
    Variable dataCRC=WaveCRC(0,data),refCRC=WaveCRC(0,refs)
    XRD_PlotWorkspace()
    String ui=XRD_PlotRoot()+":UI"
    Wave flags=$(ui+":flags")
    flags[0][0]=48
    String recipe=XRD_PlotSaveDraft("",warnIncomplete=0),win="XRDP_"+StrVarOrDefault(recipe+":plotUID","")
    XRD_TestCheck(XRD_PlotDrawRecipe(recipe,0)==0,"normal figure draws")
    String before=WinRecreation(win,4),trace=XRD143_PhaseTrace(win,TraceNameList(win,";",1),recipe+":Snapshot:Sample1",1)
    Variable oldW=NumVarOrDefault(recipe+":width",0),oldH=NumVarOrDefault(recipe+":height",0),oldLegend=NumVarOrDefault(recipe+":legendSeparate",0)
    XRD_TestCheck(strlen(trace)>0,"synthetic figure has phase marker")
    String/G $(ui+":cloudFolder153")=output
    XRD_TestCheck(XRD153_ExportSet(recipe)==0,"export all variants succeeds")
    Variable count=0
    do
        if(!strlen(IndexedFile(XRDSet153,count,".png")))
            break
        endif
        count+=1
    while(1)
    XRD_TestCheck(count==18,"16 figures and two legends")
    XRD_TestCheck(NumVarOrDefault(recipe+":width",0)==oldW && NumVarOrDefault(recipe+":height",0)==oldH && NumVarOrDefault(recipe+":legendSeparate",0)==oldLegend,"source recipe sizing and legend remain unchanged")
    XRD_TestCheck(XRD81_MarkerSize(row)==5 && WaveCRC(0,data)==dataCRC && WaveCRC(0,refs)==refCRC,"palette, raw intensity and assignment preserved")
    XRD_TestCheck(!DataFolderExists(XRD_PlotRoot()+":Export153") && !WinType("XRDP_Export153") && !WinType("XRDP_Export153_Legend"),"temporary state cleaned")
    XRD_TestCheck(cmpstr(WinRecreation(win,4),before)==0,"source graph recreation unchanged")
    String/G root:XRD154Sample=path
    Variable/G root:XRD154RawCRC=dataCRC,root:XRD154RefCRC=refCRC
    CtrlNamedBackground XRDAutoSave,stop
    SaveExperiment/C/F={1,"",0} as output+"test154.pxp"
    Print "V154 FAILURES",NumVarOrDefault("root:XRDTestFailures",0)
End

Function XRD154_TestReopen()
    Variable/G root:XRDTestFailures=0
    SVAR path=root:XRD154Sample
    Wave data=$(path+":Raw:intensity"),refs=$(path+":Assignments:refIndex")
    XRD_TestCheck(WaveCRC(0,data)==NumVarOrDefault("root:XRD154RawCRC",0) && WaveCRC(0,refs)==NumVarOrDefault("root:XRD154RefCRC",0),"synthetic raw data and assignments survive reopen")
    XRD_TestCheck(XRD81_MarkerSize(XRD_StyleIndex(1))==5,"default persists")
    Print "V154 REOPEN FAILURES",NumVarOrDefault("root:XRDTestFailures",0)
End
