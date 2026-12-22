#pragma rtGlobals=3
// Organizational metadata lives beside Measurements, so moving a row preserves all Wave paths.
Function/S XRD150_FolderBase(project)
    String project
    return project+":SampleFolders150"
End

Function XRD150_FolderNameOK(base,parent,label,exceptID)
    String base,parent,label,exceptID
    if(!strlen(label) || strlen(label)>100 || GrepString(label,"[;\\r\\n/]"))
        return 0
    endif
    if(!DataFolderExists(base))
        return 1
    endif
    String id,node
    Variable i
    for(i=0;i<CountObjects(base,4);i+=1)
        id=GetIndexedObjName(base,4,i);node=base+":"+id
        if(cmpstr(id,exceptID)!=0 && cmpstr(StrVarOrDefault(node+":parent",""),parent)==0 && CmpStr(StrVarOrDefault(node+":label",""),label,0)==0)
            return 0
        endif
    endfor
    return 1
End

Function/S XRD150_CreateFolder(project,parent,label)
    String project,parent,label
    String base=XRD150_FolderBase(project),id
    label=TrimString(label)
    if(!strlen(project) || !DataFolderExists(project+":Measurements") || (strlen(parent) && !DataFolderExists(base+":"+parent)) || !XRD150_FolderNameOK(base,parent,label,""))
        return ""
    endif
    NewDataFolder/O $base
    Variable serial=NumVarOrDefault(base+":serial",0)+1
    id="Folder"+num2istr(serial)
    NewDataFolder $(base+":"+id)
    Variable/G $(base+":serial")=serial
    String/G $(base+":"+id+":label")=label,$(base+":"+id+":parent")=parent
    return id
End

Function XRD150_ChangeFolder(project,id,parent,label)
    String project,id,parent,label
    String base=XRD150_FolderBase(project),node=base+":"+id,ancestor=parent
    label=TrimString(label)
    if(!strlen(id) || !DataFolderExists(node) || (strlen(parent) && !DataFolderExists(base+":"+parent)) || !XRD150_FolderNameOK(base,parent,label,id))
        return -1
    endif
    Variable depth=0,limit=CountObjects(base,4)
    for(depth=0;strlen(ancestor);depth+=1)
        if(cmpstr(ancestor,id)==0 || depth>=limit)
            return -1
        endif
        ancestor=StrVarOrDefault(base+":"+ancestor+":parent","")
    endfor
    String/G $(node+":parent")=parent,$(node+":label")=label
    return 0
End

Function XRD150_MoveSample(project,sample,id)
    String project,sample,id
    if(!strlen(sample) || !DataFolderExists(sample) || cmpstr(XRD80_ProjectForMeasurement(sample),project)!=0)
        return -1
    endif
    if(strlen(id) && !DataFolderExists(XRD150_FolderBase(project)+":"+id))
        return -1
    endif
    String/G $(sample+":sampleFolder150")=id
    return 0
End

Function XRD150_DeleteFolder(project,id)
    String project,id
    String base=XRD150_FolderBase(project),node=base+":"+id
    if(!strlen(id) || !DataFolderExists(node))
        return -1
    endif
    Variable i,n=CountObjects(base,4)
    for(i=0;i<n;i+=1)
        if(cmpstr(id,StrVarOrDefault(base+":"+GetIndexedObjName(base,4,i)+":parent",""))==0)
            return -1
        endif
    endfor
    // Include samples in the trash since they can still be restored.
    String measurements=project+":Measurements"
    n=CountObjects(measurements,4)
    for(i=0;i<n;i+=1)
        if(cmpstr(id,StrVarOrDefault(measurements+":"+PossiblyQuoteName(GetIndexedObjName(measurements,4,i))+":sampleFolder150",""))==0)
            return -1
        endif
    endfor
    KillDataFolder $node
    return 0
End

Function/S XRD150_FolderPath(base,id)
    String base,id
    String path="",label
    Variable depth=0,limit=CountObjects(base,4)
    for(depth=0;strlen(id) && depth<limit;depth+=1)
        label=StrVarOrDefault(base+":"+id+":label",id)
        path=label+SelectString(strlen(path)>0,""," / ")+path
        id=StrVarOrDefault(base+":"+id+":parent","")
    endfor
    return path
End

Function XRD150_SelectDestination(project)
    String project
    String base=XRD150_FolderBase(project),labels="プロジェクト直下;",id
    Variable choice=1,i,n=0
    if(DataFolderExists(base))
        n=CountObjects(base,4)
    endif
    for(i=0;i<n;i+=1)
        id=GetIndexedObjName(base,4,i)
        labels+=XRD150_FolderPath(base,id)+";"
    endfor
    Prompt choice,"移動先",popup,labels
    DoPrompt "プロジェクト内で移動",choice
    return SelectNumber(V_flag,choice,-1)
End

Function XRD150_FolderControls()
    Button folderNew150,win=XRDProjectManager,pos={15,448},size={220,24},title="フォルダを作成",proc=XRD150_FolderButton
    Button folderMove150,win=XRDProjectManager,pos={250,448},size={220,24},title="選択項目を移動",proc=XRD150_FolderButton
    Button folderRename150,win=XRDProjectManager,pos={485,448},size={220,24},title="フォルダ名を変更",proc=XRD150_FolderButton
    Button folderDelete150,win=XRDProjectManager,pos={720,448},size={230,24},title="空のフォルダを削除",proc=XRD150_FolderButton
    Button openProject,win=XRDProjectManager,pos={15,478}
    Button addProject,win=XRDProjectManager,pos={365,478}
    Button openSample,win=XRDProjectManager,pos={665,478}
End

Function XRD150_FolderButton(ba) : ButtonControl
    STRUCT WMButtonAction &ba
    if(ba.eventCode!=2)
        return 0
    endif
    ControlInfo/W=XRDProjectManager projects
    Variable row=V_value
    String tree=XRD110_TreeBase(0)
    Wave/T map=$(tree+":map"),owners=$(tree+":owners")
    Wave types=$(tree+":types")
    if(row<0 || row>=numpnts(map))
        XRD124_Alert(0,"先に一覧でプロジェクト、フォルダ、または試料を選択してください。")
        return 0
    endif
    String/G $(tree+":folderAction150")=ba.ctrlName,$(tree+":folderOwner150")=owners[row],$(tree+":folderItem150")=map[row]
    Variable/G $(tree+":folderType150")=types[row]
    Execute/P/Q "XRD150_FolderAction()"
    return 0
End

Function XRD150_FolderAction()
    if(!WinType("XRDProjectManager"))
        return 0
    endif
    String tree=XRD110_TreeBase(0),action=StrVarOrDefault(tree+":folderAction150",""),project=StrVarOrDefault(tree+":folderOwner150",""),item=StrVarOrDefault(tree+":folderItem150",""),base=XRD150_FolderBase(project)
    Variable kind=NumVarOrDefault(tree+":folderType150",0),result=-1,choice
    String current="",label="",id="",target=""
    if(kind==2)
        id=item
        current=StrVarOrDefault(base+":"+id+":parent","")
        label=StrVarOrDefault(base+":"+id+":label","")
    endif
    strswitch(action)
        case "folderNew150":
            if(kind==1)
                id=StrVarOrDefault(item+":sampleFolder150","")
            endif
            label=""
            Prompt label,"新しいフォルダの名前"
            DoPrompt "フォルダを作成",label
            if(V_flag)
                return 0
            endif
            target=id
            item=XRD150_CreateFolder(project,target,label)
            result=SelectNumber(strlen(item)>0,-1,0)
            break
        case "folderMove150":
            if(kind==0)
                XRD124_Alert(0,"移動する試料またはフォルダを選択してください。")
                return 0
            endif
            choice=XRD150_SelectDestination(project)
            if(choice<0)
                return 0
            endif
            if(choice>1)
                target=GetIndexedObjName(base,4,choice-2)
            endif
            if(kind==2)
                result=XRD150_ChangeFolder(project,id,target,label)
            else
                result=XRD150_MoveSample(project,item,target)
            endif
            break
        case "folderRename150":
            if(kind==2)
                Prompt label,"新しいフォルダ名"
                DoPrompt "フォルダ名を変更",label
                if(V_flag)
                    return 0
                endif
                target=current
                result=XRD150_ChangeFolder(project,id,target,label)
            endif
            break
        case "folderDelete150":
            if(kind==2)
                result=XRD150_DeleteFolder(project,id)
                item=SelectString(strlen(current)>0,project,current)
            endif
            break
    endswitch
    if(result<0)
        XRD124_Alert(0,"対象と名前、移動先を確認してください。削除できるのは空のフォルダです。")
        return 0
    endif
    String uid=XRD80_ProjectUID(project),ancestor=target
    SVAR expanded=$(tree+":expanded")
    expanded=RemoveFromList(uid,expanded)+uid+";"
    Variable depth=0,limit=0
    if(DataFolderExists(base))
        limit=CountObjects(base,4)
    endif
    for(depth=0;strlen(ancestor) && depth<limit;depth+=1)
        String key=uid+"/"+ancestor
        expanded=RemoveFromList(key,expanded)+key+";"
        ancestor=StrVarOrDefault(base+":"+ancestor+":parent","")
    endfor
    XRD110_TreeBuild(0)
    Wave/T map=$(tree+":map"),owners=$(tree+":owners")
    Variable i
    for(i=0;i<numpnts(map);i+=1)
        if(cmpstr(map[i],item)==0 && cmpstr(owners[i],project)==0)
            XRD110_ManagerSelect(i)
            ListBox projects,win=XRDProjectManager,selRow=i
            break
        endif
    endfor
    if(WinType("XRDCompareSelection"))
        XRD126_SyncDraft()
    endif
    XRD110_PlotTrees()
    return 0
End
