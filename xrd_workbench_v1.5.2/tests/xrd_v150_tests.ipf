#pragma rtGlobals=3
#include ":xrd_v145_tests"

Function XRD150_RunTests(output)
    String output
    Variable/G root:XRDTestFailures=0
    XRD_Init()
    Make/FREE/D/N=51 xx=20+0.1*p,yy=10+sin(p)
    String project=XRD_Project(),sample=XRD_Store(xx,yy,"synthetic150.xy")
    String uid=XRD80_MeasurementUID(sample)
    Wave measured=$(sample+":Raw:intensity")
    Variable beforeCRC=WaveCRC(0,measured)
    String/G $(sample+":sampleNumber")="032",$(sample+":composition")="x=0.10"
    XRD_TestCheck(cmpstr(XRD150_AutoLabel(sample),"x=0.10")==0,"default graph label uses composition without the serial")
    XRD_TestCheck(cmpstr(XRD150_RankLabel(XRD150_AutoLabel(sample),0),"\\f02x\\f00 = 0.10")==0,"the top label includes x")
    XRD_TestCheck(cmpstr(XRD150_RankLabel("x=-0.1",1),"−0.1")==0,"lower labels show only the signed number")
    XRD_TestCheck(cmpstr(XRD150_RankLabel("custom text",1),"custom text")==0,"custom label remains editable")
    XRD_TestCheck(strsearch(XRD150_RecipeLabel(project,"032 / x=-0.1",1),"032",0)>=0,"legacy saved figure keeps its label")

    String parent=XRD150_CreateFolder(project,"","CuFeQS")
    String child=XRD150_CreateFolder(project,parent,"1100 C")
    XRD_TestCheck(strlen(parent)>0 && strlen(child)>0,"folder and subfolder are created")
    XRD_TestCheck(!strlen(XRD150_CreateFolder(project,"","cufeqs")),"duplicate siblings are refused")
    XRD_TestCheck(XRD150_ChangeFolder(project,parent,child,"CuFeQS")<0,"a parent cannot be moved into a descendant")
    XRD_TestCheck(XRD150_MoveSample(project,sample,child)==0,"sample can move to a subfolder")
    XRD_TestCheck(XRD150_DeleteFolder(project,child)<0 && XRD150_DeleteFolder(project,parent)<0,"nonempty folders are protected")
    String tree=XRD110_TreeBase(0),projectUID=XRD80_ProjectUID(project)
    String/G $(tree+":expanded")=projectUID+";"+projectUID+"/"+parent+";"+projectUID+"/"+child+";"
    XRD110_TreeBuild(0)
    Wave/T treeRows=$(tree+":map")
    FindValue/TEXT=(sample)/TXOP=4 treeRows
    XRD_TestCheck(V_value>=0,"existing path is displayed within its subfolder")
    XRD110_Toggle(0,project,folderID=parent)
    FindValue/TEXT=(sample)/TXOP=4 treeRows
    XRD_TestCheck(V_value<0,"collapsing a folder hides its descendants")
    XRD_TestCheck(XRD150_ChangeFolder(project,child,"","N2") == 0,"subfolder can be moved and renamed")
    XRD_TestCheck(XRD150_DeleteFolder(project,parent)==0,"empty folder can be removed")
    XRD_TestCheck(cmpstr(XRD80_ResolveMeasurement(uid),sample)==0 && WaveCRC(0,measured)==beforeCRC,"folder operations preserve UID and raw intensity")

    XRD100_Admin()
    String journal="root:Packages:XRDWorkbench:ProjectTransactions"
    NewDataFolder $(journal+":TestCommitted")
    NewDataFolder $(journal+":TestCommitted:TextCopies")
    Make/O/T $(journal+":TestCommitted:TextCopies:payload"),$(journal+":TestCommitted:ops")
    NewDataFolder $(journal+":TestPending")
    NewDataFolder $(journal+":TestPending:TextCopies")
    String/G $(journal+":TestPending:state")="処理中"
    XRD100_Commit(journal+":TestCommitted")
    XRD_TestCheck(!DataFolderExists(journal+":TestCommitted:TextCopies") && WaveExists($(journal+":TestCommitted:ops")),"commit frees payload and retains operation log")
    XRD150_CompactCommittedTransactions()
    XRD_TestCheck(DataFolderExists(journal+":TestPending:TextCopies"),"compaction preserves unfinished rollback payload")
    String/G root:XRD150TestSample=sample,root:XRD150TestFolder=child
    Variable/G root:XRD150TestCRC=beforeCRC
    CtrlNamedBackground XRDAutoSave,stop
    SaveExperiment/C/F={1,"",0} as output+"test150.pxp"
    Print "V150 FAILURES",root:XRDTestFailures
End

Function XRD150_TestReopen()
    Variable/G root:XRDTestFailures=0
    SVAR sample=root:XRD150TestSample,expected=root:XRD150TestFolder
    NVAR originalCRC=root:XRD150TestCRC
    Wave measured=$(sample+":Raw:intensity")
    XRD_TestCheck(cmpstr(StrVarOrDefault(sample+":sampleFolder150",""),expected)==0,"subfolder membership survives reopening")
    XRD_TestCheck(WaveCRC(0,measured)==originalCRC,"raw intensity survives reopening")
    Print "V150 REOPEN FAILURES",root:XRDTestFailures
End
