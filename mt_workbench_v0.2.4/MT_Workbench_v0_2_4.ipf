#pragma TextEncoding="UTF-8"
#pragma rtGlobals=3
#pragma version=0.24

Menu "MT ワークベンチ"
    "操作画面を作業領域に合わせる", MT024_FitAll()
    "MT ワークベンチを開く", MTWB_Open()
    "測定データを登録", MT20_ImportOne()
    "既存Waveを登録", MTWB_WaveDialog()
    "昇温・降温を重ね描き", MTWB_Overlay()
    "接線交点法（選択試料）", MTWB_TangentDialog()
    "転移点候補と文献値を比較", MTWB_RefMatches()
    "矢印の位置を変更", MTWB_ArrowSettings()
    "グラフ書式テンプレート", MTWB_Preset()
    "全グラフを一括出力", MTWB_BatchExport()
    "温度範囲を拡大", MTWB_Zoom()
    "拡大を解除", MTWB_ResetZoom()
    "フォルダ名を変更", MTWB_RenameFolder()
    "転移点候補を個別編集", MTWB_EditCandidateDialog()
    "縦横比を直接入力", MTWB_RatioDialog()
    "文献参照値を追加", MTWB_RefAdd()
    "文献参照値一覧", MTWB_Refs()
    "1 試料の登録・管理", MTWB_Open()
    "空フォルダを削除", MT20_RemoveEmptyFolder()
    "組成・転移点比較", MT20_TransitionPlot()
    "2 データ編集", MT20_Analysis()
    "3 グラフ作成", MT20_Studio()
    "従来の操作パネル", MTWB_LegacyOpen()
End

Function MTWB_Init()
    NewDataFolder/O root:Packages
    NewDataFolder/O root:Packages:MTWB
    NewDataFolder/O root:Packages:MTWB:Data
    if(!WaveExists(root:Packages:MTWB:ids))
        Make/O/T/N=0 root:Packages:MTWB:ids,root:Packages:MTWB:labels,root:Packages:MTWB:groups
        Make/O/B/U/N=0 root:Packages:MTWB:flags
        Make/O/T/N=0 root:Packages:MTWB:refPhase,root:Packages:MTWB:refSource,root:Packages:MTWB:refKind
        Make/O/D/N=0 root:Packages:MTWB:refT
        Variable/G root:Packages:MTWB:serial=0
        Variable/G root:Packages:MTWB:ratio=4/3
        Variable/G root:Packages:MTWB:tempK=0
        Variable/G root:Packages:MTWB:units=1
        Variable/G root:Packages:MTWB:window=21
        Variable/G root:Packages:MTWB:step=1
        Variable/G root:Packages:MTWB:reversal=8
        Variable/G root:Packages:MTWB:minT=100
        Variable/G root:Packages:MTWB:maxT=1000
        Variable/G root:Packages:MTWB:depth=0.15
        Variable/G root:Packages:MTWB:distance=15
        Variable/G root:Packages:MTWB:font=16
        Variable/G root:Packages:MTWB:line=1.4
        Variable/G root:Packages:MTWB:yTicks=1
        Variable/G root:Packages:MTWB:smoothPlot=0
        String/G root:Packages:MTWB:filter=""
        String/G root:Packages:MTWB:current=""
    endif
    if(!WaveExists(root:Packages:MTWB:presetNames))
        Make/O/T/N=0 root:Packages:MTWB:presetNames
        Make/O/D/N=(0,7) root:Packages:MTWB:presetValues
        Variable/G root:Packages:MTWB:arrowDX=-0.06
        Variable/G root:Packages:MTWB:arrowDY=0.12
        Variable/G root:Packages:MTWB:majorStep=0
        Variable/G root:Packages:MTWB:axisMin=NaN
        Variable/G root:Packages:MTWB:axisMax=NaN
    endif
    // v0.1.1 migration: independent guards preserve existing saved settings.
    NVAR/Z oldOrder=root:Packages:MTWB:sgOrder
    if(!NVAR_Exists(oldOrder))
        Variable/G root:Packages:MTWB:sgOrder=2
    endif
    NVAR/Z oldMethod=root:Packages:MTWB:smoothMethod
    if(!NVAR_Exists(oldMethod))
        Variable/G root:Packages:MTWB:smoothMethod=0
    endif
    return 0
End

Function/S MTWB_Path(id)
    String id
    return "root:Packages:MTWB:Data:"+id+":"
End

Function/S MTWB_Register(t,m,h,stamp,labelText,groupText,mass)
    Wave t,m,h
    Wave/T stamp
    String labelText,groupText
    Variable mass
    MTWB_Init()
    if(numpnts(t)<3 || numpnts(t)!=numpnts(m) || numpnts(h)!=numpnts(t) || numpnts(stamp)!=numpnts(t))
        return ""
    endif
    Wave/T ids=root:Packages:MTWB:ids, labels=root:Packages:MTWB:labels, groups=root:Packages:MTWB:groups
    Wave flags=root:Packages:MTWB:flags
    NVAR serial=root:Packages:MTWB:serial
    SVAR current=root:Packages:MTWB:current
    serial+=1
    String id="S"+num2istr(serial), b=MTWB_Path(id)
    NewDataFolder/O $(RemoveEnding(b,":"))
    Duplicate/O t,$(b+"rawT")
    Duplicate/O m,$(b+"rawM")
    Duplicate/O h,$(b+"rawH")
    Duplicate/O stamp,$(b+"rawTime")
    String/G $(b+"sourceName")=labelText
    String/G $(b+"notes")=""
    Variable/G $(b+"massG")=mass
    Variable/G $(b+"offset")=0
    Variable/G $(b+"slope")=0
    Variable/G $(b+"manualTurn")=-1
    Make/O/D/N=0 $(b+"candidateT"),$(b+"candidateBranch"),$(b+"candidateScore")
    Make/O/T/N=0 $(b+"candidateKind"),$(b+"candidateMethod"),$(b+"candidateStatus")
    Variable row=numpnts(ids)
    InsertPoints row,1,ids,labels,groups,flags
    ids[row]=id;labels[row]=labelText;groups[row]=groupText;flags[row]=1
    current=id
    MTWB_Process(id)
    return id
End

// VSM format has a fixed header and Date,H(Oe),M(emu),Temp.(C) columns.
Function/S MTWB_Import(path,groupText,mode,tcol,mcol,mass,kelvin)
    String path,groupText
    Variable mode,tcol,mcol,mass,kelvin
    Variable ref,n=0,header=0,lineno=0,tt,mm,hh=NaN
    String line="",stamp="",src="",headerName=""
    Open/R/Z=2/F="MT files (*.VSM,*.CSV):.VSM,.vsm,.CSV,.csv,.txt;All Files:.*;" ref as path
    if(V_flag!=0)
        return ""
    endif
    src=S_fileName
    Make/FREE/D/N=4096 tw,mw,hw
    Make/FREE/T/N=4096 sw
    do
        FReadLine ref,line
        if(strlen(line)==0)
            break
        endif
        lineno+=1
        line=ReplaceString("\r",line,"")
        line=ReplaceString("\n",line,"")
        if(mode==0)
            if(StringMatch(LowerStr(line),"sample name=,*"))
                headerName=StringFromList(1,line,",")
            elseif(StringMatch(LowerStr(line),"sample weight=,*"))
                mass=str2num(StringFromList(1,line,","))
            elseif(StringMatch(LowerStr(line),"date,h(oe),m(emu),temp.*"))
                header=1
                continue
            endif
            if(!header)
                continue
            endif
            stamp=StringFromList(0,line,",")
            if(!GrepString(stamp,"^[0-9]{4}/"))
                continue
            endif
            hh=str2num(StringFromList(1,line,","))
            mm=str2num(StringFromList(2,line,","))
            tt=str2num(StringFromList(3,line,","))
        else
            line=ReplaceString("\t",line,",")
            tt=str2num(StringFromList(tcol-1,line,","))
            mm=str2num(StringFromList(mcol-1,line,","))
            stamp=""
        endif
        if(numtype(tt)!=0 || numtype(mm)!=0)
            if(n>0 && strlen(TrimString(line))>0)
                Close ref
                Print "Invalid row ",lineno,src
                return ""
            endif
            continue
        endif
        if(n==numpnts(tw))
            Redimension/N=(n+4096) tw,mw,hw,sw
        endif
        tw[n]=tt-kelvin*273.15;mw[n]=mm;hw[n]=hh;sw[n]=stamp
        n+=1
    while(1)
    Close ref
    if(n<3)
        return ""
    endif
    Redimension/N=(n) tw,mw,hw,sw
    if(MT20_ImportDuplicate(tw,mw,hw,sw))
        DoAlert 0,"同じ測定データが登録済みです。"
        return ""
    endif
    String id=MTWB_Register(tw,mw,hw,sw,ParseFilePath(0,src,":",1,0),groupText,mass)
    if(strlen(id))
        String/G $(MTWB_Path(id)+"headerName")=headerName
        MT21_Name(id,0)
    endif
    return id
End

Function MTWB_ImportDialog()
    MTWB_Init()
    String groupText="CuFeQS",path=""
    Variable mode=1,tcol=1,mcol=2,mass=0,kelvin=1
    Prompt groupText,"フォルダ／プロジェクト"
    Prompt mode,"形式",popup,"VSM;CSV or tab-separated"
    Prompt tcol,"温度データの列番号（CSV）"
    Prompt mcol,"磁気モーメントの列番号（CSV、emu）"
    Prompt mass,"試料質量 (g、VSMはヘッダから取得)"
    Prompt kelvin,"入力温度の単位",popup,"摂氏 (℃);絶対温度 (K)"
    DoPrompt "MTデータを読み込む",groupText,mode,tcol,mcol,mass,kelvin
    if(V_flag)
        return -1
    endif
    String id=MTWB_Import(path,groupText,mode-1,tcol,mcol,mass,kelvin-1)
    MTWB_Refresh()
    return strlen(id)>0
End

Function MTWB_WaveDialog()
    MTWB_Init()
    String tp="",mp="",labelText="Imported",groupText="Imported"
    Variable mass=0,kelvin=1,unit=1
    Prompt tp,"温度Waveのパス"
    Prompt mp,"磁気モーメントWaveのパス"
    Prompt labelText,"試料の表示名"
    Prompt groupText,"フォルダ"
    Prompt mass,"試料質量 (g)"
    Prompt kelvin,"温度",popup,"摂氏 (℃);絶対温度 (K)"
    Prompt unit,"入力単位",popup,"emu;emu/g"
    DoPrompt "既存Waveを登録",tp,mp,labelText,groupText,mass,kelvin,unit
    if(V_flag)
        return -1
    endif
    Wave/Z t=$tp,m=$mp
    if(!WaveExists(t)||!WaveExists(m)||numpnts(t)!=numpnts(m)||(unit==2 && mass<=0))
        return -1
    endif
    Duplicate/FREE/D t,tt
    Duplicate/FREE/D m,mm
    tt-=273.15*(kelvin-1)
    if(unit==2)
        mm*=mass
    endif
    Make/FREE/D/N=(numpnts(tt)) hh=NaN
    Make/FREE/T/N=(numpnts(tt)) st=""
    String id=MTWB_Register(tt,mm,hh,st,labelText,groupText,mass)
    MTWB_Refresh()
    return strlen(id)>0
End

// Hysteresis segmentation in acquisition order; short sensor jitter is not a reversal.
Function MTWB_Split(id)
    String id
    String b=MTWB_Path(id)
    Wave t=$(b+"rawT")
    Variable n=numpnts(t),dir=0,last=0,ext=0,i,j,low=0,high=0,run=1
    NVAR threshold=root:Packages:MTWB:reversal,manual=$(b+"manualTurn")
    Make/O/B/N=(n) $(b+"branch")
    Make/O/I/N=(n) $(b+"cycle")
    Wave branch=$(b+"branch"),cycle=$(b+"cycle")
    branch=0;cycle=0
    if(manual>=1 && manual<n-1)
        branch=(p<=manual) ? 1 : -1
        cycle=(p<=manual) ? 1 : 2
        return 0
    endif
    for(i=1;i<n;i+=1)
        if(t[i]<t[low])
            low=i
        endif
        if(t[i]>t[high])
            high=i
        endif
        if(t[high]-t[low]>=threshold)
            dir=(high>low) ? 1 : -1
            ext=(dir==1) ? high : low
            break
        endif
    endfor
    if(dir==0)
        return 0
    endif
    for(;i<n;i+=1)
        if((dir==1 && t[i]>=t[ext]) || (dir==-1 && t[i]<=t[ext]))
            ext=i
        elseif(abs(t[i]-t[ext])>=threshold)
            for(j=last;j<=ext;j+=1)
                branch[j]=dir;cycle[j]=run
            endfor
            last=ext+1;dir=-dir;run+=1;ext=i
        endif
    endfor
    for(j=last;j<n;j+=1)
        branch[j]=dir;cycle[j]=run
    endfor
    return 0
End

Function MTWB_Process(id)
    String id
    MTWB_Init()
    String b=MTWB_Path(id)
    Wave t=$(b+"rawT"),m=$(b+"rawM")
    NVAR mass=$(b+"massG"),offset=$(b+"offset"),slope=$(b+"slope")
    NVAR units=root:Packages:MTWB:units,k=root:Packages:MTWB:tempK
    MTWB_Split(id)
    Wave branch=$(b+"branch")
    Duplicate/O t,$(b+"plotT")
    Duplicate/O m,$(b+"plotM")
    Wave pt=$(b+"plotT"),pm=$(b+"plotM")
    pt=t+273.15*k;pm=m-offset-slope*t
    if(units==1)
        if(mass>0)
            pm/=mass
        else
            pm=NaN
        endif
    elseif(units==2)
        WaveStats/Q pm
        Variable scale=max(abs(V_min),abs(V_max))
        if(scale>0)
            pm/=scale
        else
            pm=NaN
        endif
    endif
    Duplicate/O pm,$(b+"heatM"),$(b+"coolM")
    Wave heat=$(b+"heatM"),cool=$(b+"coolM")
    heat=(branch[p]==1) ? pm[p] : NaN
    cool=(branch[p]==-1) ? pm[p] : NaN
    MTWB_Grid(id,1);MTWB_Grid(id,-1)
    MT21_BranchData(id)
    return 0
End

Function MTWB_Grid(id,dir)
    String id
    Variable dir
    String b=MTWB_Path(id),suffix=SelectString(dir==1,"C","H")
    Wave t=$(b+"rawT"),m=$(b+"plotM"),br=$(b+"branch")
    NVAR dt=root:Packages:MTWB:step,win=root:Packages:MTWB:window,k=root:Packages:MTWB:tempK,ord=root:Packages:MTWB:sgOrder,method=root:Packages:MTWB:smoothMethod
    Variable low=Inf,high=-Inf,i,j,n=0,idx,last=-1,gap
    for(i=0;i<numpnts(t);i+=1)
        if(br[i]==dir && numtype(m[i])==0)
            low=min(low,t[i]);high=max(high,t[i])
        endif
    endfor
    if(numtype(low)==0 && numtype(high)==0 && dt>0)
        low=floor(low/dt)*dt;n=min(20000,1+ceil((high-low)/dt))
    endif
    Make/O/D/N=(n) $(b+"gridT"+suffix),$(b+"gridM"+suffix),$(b+"sg"+suffix),$(b+"d1"+suffix),$(b+"d2"+suffix)
    Wave gt=$(b+"gridT"+suffix),gm=$(b+"gridM"+suffix),sg=$(b+"sg"+suffix),d1=$(b+"d1"+suffix),d2=$(b+"d2"+suffix)
    if(n<3)
        return 0
    endif
    Make/FREE/D/N=(n) sums=0,counts=0
    gt=low+p*dt+k*273.15
    for(i=0;i<numpnts(t);i+=1)
        if(br[i]!=dir || numtype(m[i])!=0)
            continue
        endif
        idx=round((t[i]-low)/dt)
        if(idx>=0 && idx<n)
            sums[idx]+=m[i];counts[idx]+=1
        endif
    endfor
    gm=(counts[p]>0) ? sums[p]/counts[p] : NaN
    for(i=0;i<n;i+=1)
        if(numtype(gm[i])==0)
            gap=i-last
            if(last>=0 && gap>1 && gap<=6)
                for(j=last+1;j<i;j+=1)
                    gm[j]=gm[last]+(gm[i]-gm[last])*(j-last)/gap
                endfor
            endif
            last=i
        endif
    endfor
    sg=gm
    if(method==0 && ord==3)
        MT20_SG3(gm,sg,d1,d2,dt)
        return 0
    endif
    Variable start=0,finish,len,w=max(5,win-mod(win+1,2))
    do
        if(start>=n)
            break
        endif
        if(numtype(gm[start])!=0)
            start+=1
            continue
        endif
        finish=start
        do
            finish+=1
        while(finish<n && numtype(gm[finish])==0)
        len=finish-start
        if(len>=w)
            Duplicate/FREE/R=[start,finish-1] gm,tmpSG
            if(method==0)
                Smooth/S=(ord) (w),tmpSG
            elseif(method==1)
                Smooth/B (w),tmpSG
            else
                Smooth/M=0 (w),tmpSG
            endif
            sg[start,finish-1]=tmpSG[p-start]
        endif
        start=finish
    while(1)
    d1=NaN;d2=NaN
    for(i=1;i<n-1;i+=1)
        if(numtype(sg[i-1]+sg[i]+sg[i+1])==0)
            d1[i]=(sg[i+1]-sg[i-1])/(2*dt)
            d2[i]=(sg[i+1]-2*sg[i]+sg[i-1])/(dt*dt)
        endif
    endfor
    return 0
End

Function MTWB_AddCandidate(id,t,br,method,score)
    String id,method
    Variable t,br,score
    String b=MTWB_Path(id)
    Wave ct=$(b+"candidateT"),cb=$(b+"candidateBranch"),cs=$(b+"candidateScore")
    Wave/T ck=$(b+"candidateKind"),cm=$(b+"candidateMethod"),st=$(b+"candidateStatus")
    Variable i=numpnts(ct)
    InsertPoints i,1,ct,cb,cs,ck,cm,st
    ct[i]=t;cb[i]=br;cs[i]=score
    ck[i]="T";cm[i]=method;st[i]="Pending"
    return i
End

Function MTWB_Detect(id)
    String id
    String b=MTWB_Path(id),suffix
    Wave ct=$(b+"candidateT"),cb=$(b+"candidateBranch"),cs=$(b+"candidateScore")
    Wave/T ck=$(b+"candidateKind"),cm=$(b+"candidateMethod"),st=$(b+"candidateStatus")
    NVAR lo=root:Packages:MTWB:minT,hi=root:Packages:MTWB:maxT,pr=root:Packages:MTWB:depth,dist=root:Packages:MTWB:distance,k=root:Packages:MTWB:tempK
    Variable i,j,dir,maxAbs,value,near,score,temp
    for(i=numpnts(ct)-1;i>=0;i-=1)
        if(cmpstr(st[i],"Pending")==0)
            DeletePoints i,1,ct,cb,cs,ck,cm,st
        endif
    endfor
    for(dir=1;dir>=-1;dir-=2)
        suffix=SelectString(dir==1,"C","H")
        Wave gt=$(b+"gridT"+suffix),d1=$(b+"d1"+suffix),d2=$(b+"d2"+suffix)
        maxAbs=0
        for(i=0;i<numpnts(d1);i+=1)
            if(numtype(d1[i])==0 && gt[i]-k*273.15>=lo && gt[i]-k*273.15<=hi)
                maxAbs=max(maxAbs,abs(d1[i]))
            endif
        endfor
        // The positive second derivative is a separate estimator, not a phase label.
        Variable maxD2=0
        for(i=2;i<numpnts(d2)-2;i+=1)
            temp=gt[i]-k*273.15
            if(temp>=lo && temp<=hi && numtype(d2[i])==0)
                maxD2=max(maxD2,d2[i])
            endif
        endfor
        if(maxD2>0)
            for(i=2;i<numpnts(d2)-2;i+=1)
                temp=gt[i]-k*273.15
                if(temp<lo || temp>hi || numtype(d2[i-1]+d2[i]+d2[i+1])!=0)
                    continue
                endif
                if(d2[i]<maxD2*max(pr,0.25) || d2[i]<d2[i-1] || d2[i]<=d2[i+1])
                    continue
                endif
                near=-1
                for(j=0;j<numpnts(ct);j+=1)
                    if(cb[j]==dir && abs(ct[j]-temp)<dist)
                        near=j
                        break
                    endif
                endfor
                if(near<0)
                    MTWB_AddCandidate(id,temp,dir,"d2M/dT2 maximum",d2[i]/maxD2)
                elseif(cmpstr(st[near],"Pending")==0 && StringMatch(cm[near],"dM/dT*"))
                    cm[near]="dM/dT; nearby d2M/dT2 maximum"
                endif
            endfor
        endif
        if(maxAbs<=0)
            continue
        endif
        for(i=2;i<numpnts(d1)-2;i+=1)
            temp=gt[i]-k*273.15
            if(temp<lo || temp>hi || numtype(d1[i-1]+d1[i]+d1[i+1])!=0)
                continue
            endif
            value=abs(d1[i]);score=value/maxAbs
            if(score<pr || value<abs(d1[i-1]) || value<=abs(d1[i+1]))
                continue
            endif
            near=-1
            for(j=0;j<numpnts(ct);j+=1)
                if(cb[j]==dir && abs(ct[j]-temp)<dist)
                    near=j
                    break
                endif
            endfor
            if(near<0)
                MTWB_AddCandidate(id,temp,dir,"dM/dT extremum",score)
            elseif(cmpstr(st[near],"Pending")==0 && score>cs[near])
                ct[near]=temp;cs[near]=score;cm[near]="dM/dT extremum"
            endif
        endfor
    endfor
    return numpnts(ct)
End

// Fit two user-chosen finite temperature intervals; no automatic phase attribution.
Function MTWB_LineFit(x,y,a,b,out)
    Wave x,y,out
    Variable a,b
    Variable i,n=0,sx=0,sy=0,sxx=0,sxy=0,den
    for(i=0;i<numpnts(x);i+=1)
        if(x[i]<a || x[i]>b || numtype(x[i]+y[i])!=0)
            continue
        endif
        n+=1;sx+=x[i];sy+=y[i];sxx+=x[i]^2;sxy+=x[i]*y[i]
    endfor
    den=n*sxx-sx^2
    if(n<3 || abs(den)<1e-12)
        return -1
    endif
    out[1]=(n*sxy-sx*sy)/den;out[0]=(sy-out[1]*sx)/n
    return 0
End

Function MTWB_Tangent(id,dir,a,b,c,d)
    String id
    Variable dir,a,b,c,d
    String path=MTWB_Path(id),suffix=SelectString(dir==1,"C","H")
    Wave x=$(path+"gridT"+suffix),y=$(path+"sg"+suffix)
    NVAR k=root:Packages:MTWB:tempK
    if(a>=b || b>=c || c>=d)
        return NaN
    endif
    Make/FREE/D/N=2 fit1,fit2
    Variable sh=k*273.15
    if(MTWB_LineFit(x,y,a+sh,b+sh,fit1)<0 || MTWB_LineFit(x,y,c+sh,d+sh,fit2)<0)
        return NaN
    endif
    if(abs(fit1[1]-fit2[1])<1e-12)
        return NaN
    endif
    return (fit2[0]-fit1[0])/(fit1[1]-fit2[1])-sh
End

Function MTWB_TangentDialog()
    MTWB_Init()
    SVAR id=root:Packages:MTWB:current
    if(!strlen(id))
        return -1
    endif
    Variable dir=1,a=350,b=390,c=450,d=500
    Prompt dir,"測定方向",popup,"昇温;降温"
    Prompt a,"急変部の開始温度 (℃)"
    Prompt b,"急変部の終了温度 (℃)"
    Prompt c,"転移後の開始温度 (℃)"
    Prompt d,"転移後の終了温度 (℃)"
    DoPrompt "接線交点法",dir,a,b,c,d
    if(V_flag)
        return -1
    endif
    dir=SelectNumber(dir==1,-1,1)
    MTWB_Process(id)
    Variable t=MTWB_Tangent(id,dir,a,b,c,d)
    if(numtype(t)!=0 || t<a || t>d)
        DoAlert 0,"指定した範囲内に有効な交点がありません。"
        return -1
    endif
    MTWB_AddCandidate(id,t,dir,"Tangents: "+num2str(a)+"-"+num2str(b)+"; "+num2str(c)+"-"+num2str(d)+" C",NaN)
    MTWB_Edit(id)
    return 0
End

Function MTWB_ArrowSettings()
    MTWB_Init()
    NVAR dx=root:Packages:MTWB:arrowDX,dy=root:Packages:MTWB:arrowDY
    Variable x=dx,y=dy
    Prompt x,"矢印ラベルの横方向の移動量（軸幅比）"
    Prompt y,"矢印ラベルの縦方向の移動量（軸高比）"
    DoPrompt "矢印の向きと長さ",x,y
    if(V_flag || abs(x)>1 || abs(y)>1)
        return -1
    endif
    dx=x;dy=y
    MTWB_Plots()
    return 0
End

Function MTWB_Preset()
    MTWB_Init()
    Wave/T names=root:Packages:MTWB:presetNames
    Wave values=root:Packages:MTWB:presetValues
    NVAR r=root:Packages:MTWB:ratio,k=root:Packages:MTWB:tempK,u=root:Packages:MTWB:units,f=root:Packages:MTWB:font,l=root:Packages:MTWB:line,y=root:Packages:MTWB:yTicks,s=root:Packages:MTWB:smoothPlot
    String name="Publication"
    Variable mode=1,i,row=-1
    Prompt name,"テンプレート名"
    Prompt mode,"操作",popup,"現在の書式を保存;読み込む"
    DoPrompt "グラフ書式テンプレート",name,mode
    if(V_flag || !strlen(name))
        return -1
    endif
    for(i=0;i<numpnts(names);i+=1)
        if(cmpstr(names[i],name)==0)
            row=i
        endif
    endfor
    if(mode==1)
        if(row<0)
            row=numpnts(names)
            InsertPoints row,1,names,values
        endif
        names[row]=name;values[row][0]=r;values[row][1]=k;values[row][2]=u;values[row][3]=f;values[row][4]=l;values[row][5]=y;values[row][6]=s
    elseif(row>=0)
        r=values[row][0];k=values[row][1];u=values[row][2];f=values[row][3];l=values[row][4];y=values[row][5];s=values[row][6]
        MTWB_Plots()
    else
        DoAlert 0,"テンプレートが見つかりません。"
    endif
    return 0
End

Function MTWB_RenameFolder()
    MTWB_Init()
    Wave/T groups=root:Packages:MTWB:groups
    SVAR filter=root:Packages:MTWB:filter
    String old=filter,newName=""
    Prompt old,"現在のフォルダ"
    Prompt newName,"新しいフォルダ名"
    DoPrompt "フォルダ名を変更",old,newName
    if(V_flag || !strlen(old) || !strlen(newName))
        return -1
    endif
    Variable i
    for(i=0;i<numpnts(groups);i+=1)
        if(cmpstr(groups[i],old)==0)
            groups[i]=newName
        endif
    endfor
    if(cmpstr(filter,old)==0)
        filter=newName
    endif
    MTWB_Refresh()
    return 0
End

Function MTWB_RefMatches()
    MTWB_Init()
    SVAR id=root:Packages:MTWB:current
    if(!strlen(id))
        return -1
    endif
    String b=MTWB_Path(id)
    Wave ct=$(b+"candidateT"),rt=root:Packages:MTWB:refT
    Wave/T phase=root:Packages:MTWB:refPhase,src=root:Packages:MTWB:refSource
    Variable tol=20,i,j,row
    Prompt tol,"文献値との許容温度差 (℃)"
    DoPrompt "文献値との比較（相の同定ではありません）",tol
    if(V_flag || tol<0)
        return -1
    endif
    NewDataFolder/O root:Packages:MTWB:Matches
    Make/O/D/N=0 root:Packages:MTWB:Matches:candidate,root:Packages:MTWB:Matches:referenceT,root:Packages:MTWB:Matches:delta
    Make/O/T/N=0 root:Packages:MTWB:Matches:phaseName,root:Packages:MTWB:Matches:citation
    Wave cw=root:Packages:MTWB:Matches:candidate,rw=root:Packages:MTWB:Matches:referenceT,dw=root:Packages:MTWB:Matches:delta
    Wave/T pw=root:Packages:MTWB:Matches:phaseName,sw=root:Packages:MTWB:Matches:citation
    for(i=0;i<numpnts(ct);i+=1)
        for(j=0;j<numpnts(rt);j+=1)
            if(abs(ct[i]-rt[j])<=tol)
                row=numpnts(cw)
                InsertPoints row,1,cw,rw,dw,pw,sw
                cw[row]=ct[i];rw[row]=rt[j];dw[row]=ct[i]-rt[j];pw[row]=phase[j];sw[row]=src[j]
            endif
        endfor
    endfor
    DoWindow/K MTWB_Matches
    Edit/N=MTWB_Matches cw,rw,dw,pw,sw
    return 0
End

Function MTWB_Overlay()
    MTWB_Init()
    Wave/T ids=root:Packages:MTWB:ids,labels=root:Packages:MTWB:labels,groups=root:Packages:MTWB:groups
    Wave flags=root:Packages:MTWB:flags
    SVAR filter=root:Packages:MTWB:filter
    NVAR ratio=root:Packages:MTWB:ratio,k=root:Packages:MTWB:tempK,u=root:Packages:MTWB:units,f=root:Packages:MTWB:font,lw=root:Packages:MTWB:line
    String b,trace,leg="",win="MTWB_OverlayGraph"
    Variable i,dir,count=0,r,g,blue
    DoWindow/K $win
    for(i=0;i<numpnts(ids);i+=1)
        if(!flags[i] || (strlen(filter)>0 && cmpstr(filter,groups[i])!=0))
            continue
        endif
        b=MTWB_Path(ids[i]);MTWB_Process(ids[i])
        Wave x=$(b+"plotT")
        for(dir=1;dir>=-1;dir-=2)
            Wave y=$(b+SelectString(dir==1,"coolM","heatM"))
            WaveStats/Q y
            if(V_npnts<2)
                continue
            endif
            if(count==0)
                Display/N=$win y vs x
            else
                AppendToGraph/W=$win y vs x
            endif
            trace=StringFromList(count,TraceNameList(win,";",1))
            r=SelectNumber(mod(i,4)==0,0,55000);g=SelectNumber(mod(i,4)==2,0,40000);blue=SelectNumber(mod(i,4)==1,0,55000)
            ModifyGraph/W=$win rgb($trace)=(r,g,blue),lSize($trace)=lw,lStyle($trace)=SelectNumber(dir==1,3,0)
            leg+=SelectString(count>0,"","\r")+"\\s("+trace+") "+MT21_Legend(labels[i])+SelectString(dir==1," Cooling"," Heating")
            count+=1
        endfor
    endfor
    if(count)
        ModifyGraph/W=$win gFont="Times New Roman",gfRelSize=4,mirror=1,standoff=0,tick=2,minor=1,width=(min(400,400*ratio)),height=(min(400,400/ratio))
        Label/W=$win bottom SelectString(k,"Temperature (°C)","Temperature (K)")
        Label/W=$win left SelectString(u==0,SelectString(u==1,"Magnetization (M/M0)","Magnetization (emu/g)"),"Magnetic moment (emu)")
        Legend/W=$win/C/N=MTLegend/J/F=0/A=RT leg
    endif
    return count
End

Function MTWB_Zoom()
    MTWB_Init()
    NVAR lo=root:Packages:MTWB:axisMin,hi=root:Packages:MTWB:axisMax,major=root:Packages:MTWB:majorStep
    Variable a=0,b=600,s=major
    Prompt a,"最低温度 (℃)"
    Prompt b,"最高温度 (℃)"
    Prompt s,"主目盛り間隔（0は自動）"
    DoPrompt "温度軸設定",a,b,s
    if(V_flag || a>=b || s<0)
        return -1
    endif
    lo=a;hi=b;major=s
    MTWB_Plots()
    return 0
End

Function MTWB_ResetZoom()
    MTWB_Init()
    NVAR lo=root:Packages:MTWB:axisMin,hi=root:Packages:MTWB:axisMax,major=root:Packages:MTWB:majorStep
    lo=NaN;hi=NaN;major=0
    MTWB_Plots()
    return 0
End

Function MTWB_BatchExport()
    NewPath/O/Q/Z MTWB_ExportPath
    if(V_flag)
        return -1
    endif
    String wins="MTWB_Heating;MTWB_Cooling;MTWB_HeatD1;MTWB_CoolD1;MTWB_HeatD2;MTWB_CoolD2;MTWB_OverlayGraph;",win
    Variable i
    for(i=0;i<ItemsInList(wins);i+=1)
        win=StringFromList(i,wins)
        if(WinType(win)==1)
            SavePICT/P=MTWB_ExportPath/WIN=$win/E=-8 as win+".pdf"
            SavePICT/P=MTWB_ExportPath/WIN=$win/E=-5/RES=300 as win+".png"
            SavePICT/P=MTWB_ExportPath/WIN=$win/E=-9 as win+".svg"
        endif
    endfor
    KillPath/Z MTWB_ExportPath
    return 0
End

Function MTWB_Edit(id)
    String id
    String b=MTWB_Path(id)
    Wave ct=$(b+"candidateT"),cb=$(b+"candidateBranch"),cs=$(b+"candidateScore")
    Wave/T ck=$(b+"candidateKind"),cm=$(b+"candidateMethod"),st=$(b+"candidateStatus")
    DoWindow/K MTWB_Candidates
    Edit/N=MTWB_Candidates ct,cb,ck,st,cm,cs
    DoWindow/T MTWB_Candidates,"編集：温度は℃、方向は+1昇温/-1降温、種類はTc/Tn/T、状態はAccepted/Pending/Rejected"
    return 0
End

Function MTWB_Manual(id)
    String id
    Variable temp=400,dir=1,type=1
    Prompt temp,"転移温度 (℃)"
    Prompt dir,"測定方向",popup,"昇温;降温"
    Prompt type,"転移点の種類",popup,"Tc;Tn;T"
    DoPrompt "転移点の矢印を追加",temp,dir,type
    if(V_flag)
        return -1
    endif
    Variable idx=MTWB_AddCandidate(id,temp,SelectNumber(dir==1,-1,1),"Manual",NaN)
    String b=MTWB_Path(id)
    Wave/T ck=$(b+"candidateKind"),st=$(b+"candidateStatus")
    ck[idx]=StringFromList(type-1,"Tc;Tn;T");st[idx]="Accepted"
    MTWB_Plots()
    return idx
End

Function MTWB_Arrows(win,id,dir)
    String win,id
    Variable dir
    String b=MTWB_Path(id)
    Wave ct=$(b+"candidateT"),cb=$(b+"candidateBranch"),pt=$(b+"plotT"),pm=$(b+"plotM"),br=$(b+"branch")
    Wave/T ck=$(b+"candidateKind"),st=$(b+"candidateStatus")
    NVAR k=root:Packages:MTWB:tempK,adx=root:Packages:MTWB:arrowDX,ady=root:Packages:MTWB:arrowDY
    Variable i,j,best,d,y,x,dx,dy,lo,hi,bot,top,tx,ty,align,af
    GetAxis/W=$win/Q bottom
    lo=V_min;hi=V_max;dx=(V_max-V_min)*adx
    GetAxis/W=$win/Q left
    bot=V_min;top=V_max;dy=(V_max-V_min)*ady
    for(i=0;i<numpnts(ct);i+=1)
        if(cmpstr(st[i],"Accepted")!=0 || cb[i]!=dir || numtype(ct[i])!=0)
            continue
        endif
        x=ct[i]+273.15*k;best=-1;d=Inf
        for(j=0;j<numpnts(pt);j+=1)
            if(br[j]==dir && numtype(pm[j])==0 && abs(pt[j]-x)<d)
                d=abs(pt[j]-x);best=j
            endif
        endfor
        if(best<0 || d>5)
            continue
        endif
        y=pm[best]
        af=12;tx=x+dx;ty=y+dy;align=0
        if(cmpstr(win,"MT20_AnalysisPanel#MTGraph")==0)
            af=MT22_ArrowSize(win,1)
            tx=x+(hi-lo)*SelectNumber(x>lo+0.65*(hi-lo),0.10,-0.15)
            ty=y+(top-bot)*SelectNumber(y>bot+0.7*(top-bot),0.13,-0.13)
            tx=max(lo+0.025*(hi-lo),min(hi-0.025*(hi-lo),tx))
            ty=max(bot+0.045*(top-bot),min(top-0.045*(top-bot),ty))
            align=SelectNumber(tx>lo+0.68*(hi-lo),0,2)
        endif
        SetDrawEnv/W=$win xcoord=bottom,ycoord=left,linefgc=(0,0,0),arrow=1,arrowlen=7
        DrawLine/W=$win tx,ty,pt[best],y
        SetDrawEnv/W=$win xcoord=bottom,ycoord=left,fsize=af,fname="Times New Roman",textxjust=align,textyjust=1
        DrawText/W=$win tx,ty,MT22_ArrowLabel(ck[i],x,k)
    endfor
    return 0
End

Function MTWB_Plot(win,dir,kind)
    String win
    Variable dir,kind
    MTWB_Init()
    Wave/T ids=root:Packages:MTWB:ids,labels=root:Packages:MTWB:labels,groups=root:Packages:MTWB:groups
    Wave flags=root:Packages:MTWB:flags
    NVAR ratio=root:Packages:MTWB:ratio,k=root:Packages:MTWB:tempK,units=root:Packages:MTWB:units,font=root:Packages:MTWB:font,lw=root:Packages:MTWB:line,yTicks=root:Packages:MTWB:yTicks,sm=root:Packages:MTWB:smoothPlot
    NVAR major=root:Packages:MTWB:majorStep,amin=root:Packages:MTWB:axisMin,amax=root:Packages:MTWB:axisMax
    SVAR filter=root:Packages:MTWB:filter
    String b,suffix=SelectString(dir==1,"C","H"),legendText="",trace,yl
    Variable i,count=0,r,g,blue
    DoWindow/K $win
    for(i=0;i<numpnts(ids);i+=1)
        if(!flags[i] || (strlen(filter)>0 && cmpstr(filter,groups[i])!=0))
            continue
        endif
        b=MTWB_Path(ids[i])
        MTWB_Process(ids[i])
        if(kind==0 && !sm)
            Wave x=$(b+"plotT"),y=$(b+SelectString(dir==1,"coolM","heatM"))
        else
            Wave x=$(b+"gridT"+suffix),y=$(b+SelectString(kind==0,SelectString(kind==1,"d2","d1"),"sg")+suffix)
        endif
        if(numpnts(y)<2)
            continue
        endif
        WaveStats/Q y
        if(V_npnts<2)
            continue
        endif
        if(count==0)
            Display/N=$win y vs x
        else
            AppendToGraph/W=$win y vs x
        endif
        trace=StringFromList(count,TraceNameList(win,";",1))
        r=SelectNumber(mod(i,4)==0,0,55000);g=SelectNumber(mod(i,4)==2,0,40000);blue=SelectNumber(mod(i,4)==1,0,55000)
        ModifyGraph/W=$win rgb($trace)=(r,g,blue),lSize($trace)=lw
        legendText+=SelectString(count>0,"","\r")+"\\s("+trace+") "+MT21_Legend(labels[i])
        count+=1
    endfor
    if(count==0)
        return 0
    endif
    ModifyGraph/W=$win gFont="Times New Roman",gfRelSize=4,mirror=1,standoff=0,tick=2,minor=1,width=(min(400,400*ratio)),height=(min(400,400/ratio))
    yl=SelectString(units==0,SelectString(units==1,"Magnetization (M/M0)","Magnetization (emu/g)"),"Magnetic moment (emu)")
    if(kind>0)
        yl=SelectString(kind==1,"d²M/dT²","dM/dT")+" ("+SelectString(units==0,SelectString(units==1,"1","emu/g"),"emu")+SelectString(k,"/°C","/K")+SelectString(kind==1,"²) ",")")
    endif
    Label/W=$win bottom SelectString(k,"Temperature (°C)","Temperature (K)")
    Label/W=$win left yl
    if(!yTicks)
        ModifyGraph/W=$win noLabel(left)=1,tick(left)=3,mirror(left)=2
    endif
    if(major>0)
        ModifyGraph/W=$win manTick(bottom)={0,major,0,0},manMinor(bottom)={1,0}
    endif
    if(numtype(amin+amax)==0 && amax>amin)
        SetAxis/W=$win bottom amin+273.15*k,amax+273.15*k
    endif
    if(ratio<0.8)
        Legend/W=$win/C/N=MTLegend/J/F=0/A=RT/H=15 ("\\Z10"+legendText)
    else
        Legend/W=$win/C/N=MTLegend/J/F=0/A=RT legendText
    endif
    DoWindow/T $win,SelectString(dir==1,"Cooling","Heating")+SelectString(kind==0,SelectString(kind==1," - d2M/dT2"," - dM/dT")," - MT")
    if(kind==0)
        for(i=0;i<numpnts(ids);i+=1)
            if(flags[i] && (strlen(filter)==0 || cmpstr(filter,groups[i])==0))
                MTWB_Arrows(win,ids[i],dir)
            endif
        endfor
    endif
    return count
End

Function MTWB_Plots()
    MTWB_Plot("MTWB_Heating",1,0)
    MTWB_Plot("MTWB_Cooling",-1,0)
    return 0
End

Function MTWB_Diagnostics()
    MTWB_Plot("MTWB_HeatD1",1,1);MTWB_Plot("MTWB_CoolD1",-1,1)
    MTWB_Plot("MTWB_HeatD2",1,2);MTWB_Plot("MTWB_CoolD2",-1,2)
    return 0
End

Function MTWB_Refresh()
    MTWB_Init()
    Wave/T ids=root:Packages:MTWB:ids,labels=root:Packages:MTWB:labels,groups=root:Packages:MTWB:groups
    Wave flags=root:Packages:MTWB:flags
    Make/O/T/N=(numpnts(ids),4) root:Packages:MTWB:rows
    Wave/T rows=root:Packages:MTWB:rows
    rows[][0]=SelectString(flags[p],"非表示","表示");rows[][1]=ids[p];rows[][2]=groups[p];rows[][3]=labels[p]
    return 0
End

Function MTWB_Metadata(id)
    String id
    String b=MTWB_Path(id)
    Wave/T ids=root:Packages:MTWB:ids,labels=root:Packages:MTWB:labels,groups=root:Packages:MTWB:groups
    NVAR mass=$(b+"massG"),offset=$(b+"offset"),slope=$(b+"slope"),turn=$(b+"manualTurn")
    SVAR notes=$(b+"notes")
    Variable i,row=-1
    for(i=0;i<numpnts(ids);i+=1)
        if(cmpstr(ids[i],id)==0)
            row=i
        endif
    endfor
    if(row<0)
        return -1
    endif
    String labelText=labels[row],groupText=groups[row],memo=notes
    Variable mv=mass,off=offset,sl=slope,tr=turn
    Prompt labelText,"凡例／試料名"
    Prompt groupText,"フォルダ（移動／名称変更）"
    Prompt memo,"組成／焼成条件／メモ"
    Prompt mv,"試料質量 (g)"
    Prompt off,"バックグラウンド定数 (emu)"
    Prompt sl,"バックグラウンド傾き (emu/℃)"
    Prompt tr,"折り返し点の行番号（-1は自動）"
    DoPrompt "試料情報",labelText,groupText,memo,mv,off,sl,tr
    if(V_flag || mv<0)
        return -1
    endif
    if(!MT20_ValidPath(groupText))
        DoAlert 0,"フォルダ名に使用できない文字があります。"
        return -1
    endif
    labels[row]=labelText;groups[row]=groupText;notes=memo
    mass=mv;offset=off;slope=sl;turn=tr
    MTWB_Process(id);MTWB_Refresh()
    return 0
End

// Display aspect ratio is horizontal:vertical. Legacy decimals still work.
Function MTWB_ParseRatio(value)
    String value
    String v=ReplaceString("：",value,":")
    v=ReplaceString("０",v,"0")
    v=ReplaceString("１",v,"1")
    v=ReplaceString("２",v,"2")
    v=ReplaceString("３",v,"3")
    v=ReplaceString("４",v,"4")
    v=ReplaceString("５",v,"5")
    v=ReplaceString("６",v,"6")
    v=ReplaceString("７",v,"7")
    v=ReplaceString("８",v,"8")
    v=ReplaceString("９",v,"9")
    v=ReplaceString(" ",v,"")
    v=ReplaceString("　",v,"")
    if(!GrepString(v,"^[0-9]+([.][0-9]+)?(:[0-9]+([.][0-9]+)?)?$"))
        return NaN
    endif
    Variable a=str2num(StringFromList(0,v,":")),d=1
    if(ItemsInList(v,":")==2)
        d=str2num(StringFromList(1,v,":"))
    endif
    if(numtype(a+d)!=0 || a<=0 || d<=0 || a/d<0.1 || a/d>10)
        return NaN
    endif
    return a/d
End

Function/S MTWB_RatioText(r)
    Variable r
    Variable i,n
    for(i=1;i<=100;i+=1)
        n=round(r*i)
        if(n>0 && abs(r-n/i)<1e-8)
            return num2istr(n)+":"+num2istr(i)
        endif
    endfor
    return num2str(r)+":1"
End

Function MTWB_SwitchPlot()
    Variable pick=1
    Prompt pick,"表示するグラフ",popup,"昇温;冷却;重ね描き;昇温一次微分;冷却一次微分;昇温二次微分;冷却二次微分"
    DoPrompt "グラフを前面に表示",pick
    if(V_flag)
        return -1
    endif
    String win=StringFromList(pick-1,"MTWB_Heating;MTWB_Cooling;MTWB_OverlayGraph;MTWB_HeatD1;MTWB_CoolD1;MTWB_HeatD2;MTWB_CoolD2")
    if(WinType(win)!=1)
        if(pick==3)
            MTWB_Overlay()
        elseif(pick<=2)
            MTWB_Plots()
        else
            MTWB_Diagnostics()
        endif
    endif
    if(WinType(win)==1)
        DoWindow/F $win
    else
        DoAlert 0,"表示できるデータがありません。試料の表示設定を確認してください。"
    endif
    return 0
End

Function MTWB_RatioDialog()
    MTWB_Init()
    NVAR r=root:Packages:MTWB:ratio
    String t=MTWB_RatioText(r)
    Prompt t,"横:縦（例 1:2、4:3、16:9）"
    DoPrompt "グラフの縦横比",t
    if(V_flag)
        return -1
    endif
    Variable v=MTWB_ParseRatio(t)
    if(numtype(v)!=0)
        DoAlert 0,"正の横:縦を入力してください（1:10～10:1）。"
        return -1
    endif
    r=v
    MTWB_Redraw()
    return 0
End

Function MTWB_RedrawIfOpen()
    if(WinType("MTWB_Heating")==1 || WinType("MTWB_Cooling")==1 || WinType("MTWB_OverlayGraph")==1 || WinType("MTWB_HeatD1")==1 || WinType("MTWB_CoolD1")==1 || WinType("MTWB_HeatD2")==1 || WinType("MTWB_CoolD2")==1)
        MTWB_Redraw()
    endif
    return 0
End

Function MTWB_Redraw()
    Variable overlay=WinType("MTWB_OverlayGraph")==1
    Variable diag=WinType("MTWB_HeatD1")==1 || WinType("MTWB_CoolD1")==1 || WinType("MTWB_HeatD2")==1 || WinType("MTWB_CoolD2")==1
    MTWB_Plots()
    if(overlay)
        MTWB_Overlay()
    endif
    if(diag)
        MTWB_Diagnostics()
    endif
    return 0
End

Function MTWB_Style()
    NVAR ratio=root:Packages:MTWB:ratio,k=root:Packages:MTWB:tempK,u=root:Packages:MTWB:units,f=root:Packages:MTWB:font,l=root:Packages:MTWB:line,y=root:Packages:MTWB:yTicks,s=root:Packages:MTWB:smoothPlot
    String ratioText=MTWB_RatioText(ratio)
    Variable kv=k+1,uv=u+1,fv=f,lv=l,yv=y+1,sv=s+1
    Prompt ratioText,"横:縦（例 1:2, 4:3, 16:9）"
    Prompt kv,"温度",popup,"摂氏 (℃);絶対温度 (K)"
    Prompt uv,"縦軸の単位",popup,"emu;emu/g;M/M0"
    Prompt fv,"文字サイズ"
    Prompt lv,"線幅"
    Prompt yv,"縦軸の数値表示",popup,"非表示;表示"
    Prompt sv,"表示データ",popup,"元データ;平滑化データ"
    DoPrompt "グラフ書式設定",ratioText,kv,uv,fv,lv,yv,sv
    Variable r=MTWB_ParseRatio(ratioText)
    if(V_flag)
        return -1
    endif
    if(numtype(r)!=0 || fv<6 || lv<=0)
        DoAlert 0,"縦横比は横:縦（例 1:2）で入力してください。0や負数は不可です。"
        return -1
    endif
    ratio=r;k=kv-1;u=uv-1;f=fv;l=lv;y=yv-1;s=sv-1
    MTWB_Redraw()
    return 0
End

Function MTWB_Settings()
    MTWB_Init()
    NVAR w=root:Packages:MTWB:window,dt=root:Packages:MTWB:step,rev=root:Packages:MTWB:reversal,lo=root:Packages:MTWB:minT,hi=root:Packages:MTWB:maxT,pr=root:Packages:MTWB:depth,dist=root:Packages:MTWB:distance
    NVAR ord=root:Packages:MTWB:sgOrder,method=root:Packages:MTWB:smoothMethod
    Variable wv=w,dv=dt,rv=rev,lv=lo,hv=hi,pv=pr,sv=dist,ov=ord-1,mv=method+1
    Prompt wv,"平滑化窓（5以上の奇数）"
    Prompt dv,"温度グリッド間隔 (℃)"
    Prompt rv,"折り返し検出幅 (℃)"
    Prompt lv,"候補検出の最低温度 (℃)"
    Prompt hv,"候補検出の最高温度 (℃)"
    Prompt pv,"微分の相対しきい値 (0～1)"
    Prompt sv,"候補間の最小温度差 (℃)"
    Prompt ov,"SG多項式次数",popup,"2;3;4"
    Prompt mv,"平滑化方式",popup,"Savitzky-Golay;移動平均;移動中央値"
    DoPrompt "解析設定",wv,dv,rv,lv,hv,pv,sv,ov,mv
    if(V_flag || wv<5 || mod(wv,2)!=1 || dv<=0 || rv<=0 || hv<=lv || pv<0 || pv>1 || sv<=0)
        return -1
    endif
    w=wv;dt=dv;rev=rv;lo=lv;hi=hv;pr=pv;dist=sv;ord=ov+1;method=mv-1
    MTWB_Plots()
    return 0
End

Function MTWB_Refs()
    Wave/T phase=root:Packages:MTWB:refPhase,src=root:Packages:MTWB:refSource,kind=root:Packages:MTWB:refKind
    Wave t=root:Packages:MTWB:refT
    DoWindow/K MTWB_Reference
    Edit/N=MTWB_Reference phase,kind,t,src
    return 0
End

Function MTWB_RefAdd()
    String phase="",src="",kind="Tc"
    Variable t=400
    Prompt phase,"相名・化学組成"
    Prompt src,"文献・DOI・測定条件"
    Prompt kind,"キュリー点／ネール点／その他"
    Prompt t,"温度 (℃)"
    DoPrompt "文献参照値を追加",phase,src,kind,t
    if(V_flag || strlen(src)==0)
        return -1
    endif
    Wave/T pw=root:Packages:MTWB:refPhase,sw=root:Packages:MTWB:refSource,kw=root:Packages:MTWB:refKind
    Wave tw=root:Packages:MTWB:refT
    Variable i=numpnts(tw)
    InsertPoints i,1,pw,sw,kw,tw
    pw[i]=phase;sw[i]=src;kw[i]=kind;tw[i]=t
    return 0
End

Function MTWB_Summary()
    Wave/T ids=root:Packages:MTWB:ids,labels=root:Packages:MTWB:labels
    NewDataFolder/O root:Packages:MTWB:Summary
    Make/O/T/N=0 root:Packages:MTWB:Summary:sample,root:Packages:MTWB:Summary:kind,root:Packages:MTWB:Summary:method,root:Packages:MTWB:Summary:status
    Make/O/D/N=0 root:Packages:MTWB:Summary:temperature,root:Packages:MTWB:Summary:branch
    Wave/T sam=root:Packages:MTWB:Summary:sample,kind=root:Packages:MTWB:Summary:kind,method=root:Packages:MTWB:Summary:method,status=root:Packages:MTWB:Summary:status
    Wave temp=root:Packages:MTWB:Summary:temperature,branch=root:Packages:MTWB:Summary:branch
    String b
    Variable i,j,row
    for(i=0;i<numpnts(ids);i+=1)
        b=MTWB_Path(ids[i])
        Wave ct=$(b+"candidateT"),cb=$(b+"candidateBranch")
        Wave/T ck=$(b+"candidateKind"),cm=$(b+"candidateMethod"),cs=$(b+"candidateStatus")
        for(j=0;j<numpnts(ct);j+=1)
            row=numpnts(temp)
            InsertPoints row,1,sam,kind,method,status,temp,branch
            sam[row]=labels[i];kind[row]=ck[j];method[row]=cm[j];status[row]=cs[j];temp[row]=ct[j];branch[row]=cb[j]
        endfor
    endfor
    DoWindow/K MTWB_SummaryTable
    Edit/N=MTWB_SummaryTable sam,branch,temp,kind,status,method
    return 0
End

Function MTWB_Export()
    Variable fmt=1
    String win="MTWB_Heating"
    Prompt win,"対象グラフ",popup,"MTWB_Heating;MTWB_Cooling;MTWB_HeatD1;MTWB_CoolD1;MTWB_HeatD2;MTWB_CoolD2;MTWB_OverlayGraph"
    Prompt fmt,"形式",popup,"PDF;PNG;SVG"
    DoPrompt "グラフを出力",win,fmt
    if(V_flag || WinType(win)!=1)
        return -1
    endif
    if(fmt==1)
        SavePICT/WIN=$win/E=-8
    elseif(fmt==2)
        SavePICT/WIN=$win/E=-5/RES=300
    else
        SavePICT/WIN=$win/E=-9
    endif
    return 0
End

Function MTWB_ExportCSV(id)
    String id
    String b=MTWB_Path(id)
    Wave t=$(b+"rawT"),m=$(b+"rawM"),h=$(b+"rawH"),br=$(b+"branch"),cy=$(b+"cycle")
    Wave/T st=$(b+"rawTime")
    Variable ref,i
    Open/D/F="CSV (*.csv):.csv;" ref as id+".csv"
    if(strlen(S_fileName)==0)
        return -1
    endif
    Open ref as S_fileName
    fprintf ref,"Time,H_Oe,M_emu,T_C,Branch,Cycle\r\n"
    for(i=0;i<numpnts(t);i+=1)
        fprintf ref,"%s,%.12g,%.12g,%.12g,%d,%d\r\n",st[i],h[i],m[i],t[i],br[i],cy[i]
    endfor
    Close ref
    return 0
End

Function MTWB_Button(ba) : ButtonControl
    STRUCT WMButtonAction &ba
    if(ba.eventCode!=2)
        return 0
    endif
    SVAR cur=root:Packages:MTWB:current,filter=root:Packages:MTWB:filter
    Wave/T ids=root:Packages:MTWB:ids
    Wave flags=root:Packages:MTWB:flags
    strswitch(ba.ctrlName)
        case "import":
            MTWB_ImportDialog()
            break
        case "waves":
            MTWB_WaveDialog()
            break
        case "all":
            flags=1
            MTWB_RedrawIfOpen()
            break
        case "clear":
            flags=0
            MTWB_RedrawIfOpen()
            break
        case "toggle":
            Variable i
            for(i=0;i<numpnts(ids);i+=1)
                if(cmpstr(ids[i],cur)==0)
                    flags[i]=!flags[i]
                endif
            endfor
            MTWB_RedrawIfOpen()
            break
        case "filter":
            Wave/T groups=root:Packages:MTWB:groups
            String choices="すべて;",g
            Variable j
            for(j=0;j<numpnts(groups);j+=1)
                g=groups[j]
                if(strlen(g) && WhichListItem(g,choices)<0)
                    choices+=g+";"
                endif
            endfor
            Variable pick=1
            if(strlen(filter) && WhichListItem(filter,choices)>=0)
                pick=WhichListItem(filter,choices)+1
            endif
            Prompt pick,"フォルダ",popup,choices
            DoPrompt "フォルダを選択",pick
            if(!V_flag)
                filter=SelectString(pick==1,StringFromList(pick-1,choices),"")
                MTWB_Redraw()
            endif
            break
        case "switchPlot":
            MTWB_SwitchPlot()
            break
        case "ratio":
            MTWB_RatioDialog()
            break
        case "overlay":
            MTWB_Overlay()
            break
        case "rename":
            MTWB_RenameFolder()
            break
        case "editOne":
            MTWB_EditCandidateDialog()
            break
        case "tangent":
            MTWB_TangentDialog()
            break
        case "batch":
            MTWB_BatchExport()
            break
        case "plots":
            MTWB_Plots()
            break
        case "diag":
            MTWB_Diagnostics()
            break
        case "style":
            MTWB_Style()
            break
        case "settings":
            MTWB_Settings()
            break
        case "metadata":
            if(strlen(cur))
                MTWB_Metadata(cur)
            endif
            break
        case "detect":
            if(strlen(cur))
                MTWB_Process(cur);MTWB_Detect(cur);MTWB_Edit(cur)
            endif
            break
        case "manual":
            if(strlen(cur))
                MTWB_Manual(cur)
            endif
            break
        case "edit":
            if(strlen(cur))
                MTWB_Edit(cur)
            endif
            break
        case "summary":
            MTWB_Summary()
            break
        case "refs":
            MTWB_Refs()
            break
        case "refAdd":
            MTWB_RefAdd()
            break
        case "export":
            MTWB_Export()
            break
        case "csv":
            if(strlen(cur))
                MTWB_ExportCSV(cur)
            endif
            break
    endswitch
    MTWB_Refresh()
    return 0
End

Function MTWB_List(la) : ListBoxControl
    STRUCT WMListboxAction &la
    if(la.eventCode==3 || la.eventCode==4 || la.eventCode==5)
        Wave/T ids=root:Packages:MTWB:ids
        SVAR cur=root:Packages:MTWB:current
        if(la.row>=0 && la.row<numpnts(ids))
            cur=ids[la.row]
        endif
    endif
    return 0
End

Function MTWB_LegacyOpen()
    MTWB_Init();MTWB_Refresh()
    SVAR current=root:Packages:MTWB:current
    Wave/T ids=root:Packages:MTWB:ids
    if(!strlen(current) && numpnts(ids)>0)
        current=ids[0]
    endif
    DoWindow/K MTWorkbench
    NewPanel/N=MTWorkbench/W=(565,36,1055,506) as "MT ワークベンチ v0.1.2"
    TitleBox h1,pos={12,9},title="1  試料の登録・選択",frame=0,fSize=15
    Variable selected=-1,i
    for(i=0;i<numpnts(ids);i+=1)
        if(cmpstr(ids[i],current)==0)
            selected=i
        endif
    endfor
    Make/O/T/N=4 root:Packages:MTWB:columnTitles={"状態","ID","フォルダ","凡例名"}
    ListBox samples,pos={12,33},size={466,116},listWave=root:Packages:MTWB:rows,mode=1,selRow=selected,row=-1,widths={42,36,105,283},titleWave=root:Packages:MTWB:columnTitles,userColumnResize=1,proc=MTWB_List
    SetVariable active,pos={12,154},size={175,18},title="操作対象",value=root:Packages:MTWB:current,noedit=1
    SetVariable groupView,pos={195,154},size={283,18},title="絞込",value=root:Packages:MTWB:filter,noedit=1
    TitleBox h257,pos={12,257},title="2  グラフを作る",frame=0,fSize=15
    TitleBox h327,pos={12,327},title="3  転移点を解析する",frame=0,fSize=15
    TitleBox h397,pos={12,397},title="4  出力・保存",frame=0,fSize=15
    Button import,pos={12,178},size={150,23},title="VSM・CSV追加",proc=MTWB_Button
    Button waves,pos={170,178},size={150,23},title="既存Wave追加",proc=MTWB_Button
    Button metadata,pos={328,178},size={150,23},title="試料情報編集",proc=MTWB_Button
    Button toggle,pos={12,205},size={150,23},title="表示／非表示",proc=MTWB_Button
    Button all,pos={170,205},size={150,23},title="全試料表示",proc=MTWB_Button
    Button clear,pos={328,205},size={150,23},title="全試料非表示",proc=MTWB_Button
    Button filter,pos={12,232},size={150,23},title="フォルダ選択",proc=MTWB_Button
    Button rename,pos={170,232},size={150,23},title="フォルダ名変更",proc=MTWB_Button
    Button switchPlot,pos={328,232},size={150,23},title="グラフ切替",proc=MTWB_Button
    Button plots,pos={12,275},size={150,23},title="昇温・冷却を描画",proc=MTWB_Button
    Button overlay,pos={170,275},size={150,23},title="昇温・冷却を重ねる",proc=MTWB_Button
    Button diag,pos={328,275},size={150,23},title="微分グラフ",proc=MTWB_Button
    Button ratio,pos={12,302},size={150,23},title="縦横比（横:縦）",proc=MTWB_Button
    Button style,pos={170,302},size={150,23},title="グラフ書式",proc=MTWB_Button
    Button settings,pos={328,302},size={150,23},title="解析条件",proc=MTWB_Button
    Button detect,pos={12,345},size={150,23},title="転移点を探す",proc=MTWB_Button
    Button manual,pos={170,345},size={150,23},title="Tc・Tnを追加",proc=MTWB_Button
    Button editOne,pos={328,345},size={150,23},title="Tc・Tnを修正",proc=MTWB_Button
    Button edit,pos={12,372},size={150,23},title="候補一覧を編集",proc=MTWB_Button
    Button summary,pos={170,372},size={150,23},title="全試料の転移点",proc=MTWB_Button
    Button tangent,pos={328,372},size={150,23},title="接線交点法",proc=MTWB_Button
    Button export,pos={12,415},size={150,23},title="グラフ出力",proc=MTWB_Button
    Button batch,pos={170,415},size={150,23},title="全グラフ出力",proc=MTWB_Button
    Button csv,pos={328,415},size={150,23},title="CSV出力",proc=MTWB_Button
    TitleBox hint,pos={12,444},title="行を選択 → 操作。追加・文献・詳細設定は上部MTメニュー。",frame=0,fSize=10
    MT024_Attach("MTWorkbench")
    return 0
End


Function MTWB_EditCandidateDialog()
    MTWB_Init()
    SVAR id=root:Packages:MTWB:current
    if(!strlen(id))
        DoAlert 0,"試料を選択してください。"
        return -1
    endif
    String b=MTWB_Path(id)
    Wave/Z ct=$(b+"candidateT"),cb=$(b+"candidateBranch")
    Wave/T/Z ck=$(b+"candidateKind"),st=$(b+"candidateStatus")
    if(!WaveExists(ct)||!WaveExists(cb)||!WaveExists(ck)||!WaveExists(st))
        return -1
    endif
    if(numpnts(ct)==0)
        DoAlert 0,"転移点候補がありません。"
        return -1
    endif
    MTWB_Edit(id)
    Variable row=0
    Prompt row,"候補表の行番号（0から開始）"
    DoPrompt "編集する候補を指定",row
    if(V_flag || numtype(row)!=0 || row!=floor(row) || row<0 || row>=numpnts(ct))
        return -1
    endif
    Variable t=ct[row],dir=SelectNumber(cb[row]==1,2,1),typ=3,status=2
    if(cmpstr(ck[row],"Tc")==0)
        typ=1
    elseif(cmpstr(ck[row],"Tn")==0)
        typ=2
    endif
    if(cmpstr(st[row],"Accepted")==0)
        status=1
    elseif(cmpstr(st[row],"Rejected")==0)
        status=3
    endif
    Prompt t,"転移温度 (℃)"
    Prompt dir,"測定方向",popup,"昇温;降温"
    Prompt typ,"転移点の種類",popup,"キュリー点;ネール点;その他"
    Prompt status,"採用状態",popup,"採用;未判定;却下"
    DoPrompt "転移点を編集",t,dir,typ,status
    if(V_flag || numtype(t)!=0)
        return -1
    endif
    ct[row]=t
    cb[row]=SelectNumber(dir==1,-1,1)
    ck[row]=StringFromList(typ-1,"Tc;Tn;T")
    st[row]=StringFromList(status-1,"Accepted;Pending;Rejected")
    MTWB_Plots()
    return 0
End
 
// v0.2.0: native cubic local polynomial, direct derivatives on each finite run.
Function MT20_SG3(src,sm,d1,d2,dt)
    Wave src,sm,d1,d2
    Variable dt
    NVAR/Z pct=root:Packages:MTWB:sgPercent
    Variable percentage=7
    if(NVAR_Exists(pct))
        percentage=pct
    endif
    Variable n=numpnts(src),a=0,b,j,i,q,w,h,c,x,z,s0,s2,s4,s6,v0,v1,v2,v3,den0,den1,p0,p1,p2,p3
    sm=NaN;d1=NaN;d2=NaN
    do
        if(a>=n)
            break
        endif
        if(numtype(src[a])!=0)
            a+=1
            continue
        endif
        b=a
        do
            b+=1
        while(b<n && numtype(src[b])==0)
        w=max(5,floor((b-a)*percentage/100))
        w=w+mod(w+1,2)
        w=min(w,b-a-mod(b-a+1,2))
        if(w<5)
            sm[a,b-1]=src[p]
            a=b
            continue
        endif
        h=(w-1)/2;s0=w;s2=0;s4=0;s6=0
        for(j=-h;j<=h;j+=1)
            s2+=j^2;s4+=j^4;s6+=j^6
        endfor
        den0=s0*s4-s2*s2;den1=s2*s6-s4*s4
        for(i=a;i<b;i+=1)
            c=max(a+h,min(b-1-h,i));x=i-c
            v0=0;v1=0;v2=0;v3=0
            for(j=-h;j<=h;j+=1)
                z=src[c+j];v0+=z;v1+=z*j;v2+=z*j*j;v3+=z*j*j*j
            endfor
            p0=(s4*v0-s2*v2)/den0;p2=(s0*v2-s2*v0)/den0
            p1=(s6*v1-s4*v3)/den1;p3=(s2*v3-s4*v1)/den1
            sm[i]=p0+p1*x+p2*x*x+p3*x*x*x
            d1[i]=(p1+2*p2*x+3*p3*x*x)/dt
            d2[i]=(2*p2+6*p3*x)/(dt*dt)
        endfor
        a=b
    while(1)
    return 0
End

Function MT20_Init()
    MTWB_Init()
    NVAR/Z ver=root:Packages:MTWB:mt20Ready
    if(!NVAR_Exists(ver))
        Variable/G root:Packages:MTWB:mt20Ready=1
        Variable/G root:Packages:MTWB:sgPercent=7
        Variable/G root:Packages:MTWB:sgOrder=3
        Variable/G root:Packages:MTWB:smoothMethod=0
        Variable/G root:Packages:MTWB:units=0
        Variable/G root:Packages:MTWB:depth=0.25
        String/G root:Packages:MTWB:folderPath=""
        String/G root:Packages:MTWB:searchText=""
        Make/O/T/N=0 root:Packages:MTWB:folders
        String/G root:Packages:MTWB:analysisID=""
        Variable/G root:Packages:MTWB:analysisD1=0
        Variable/G root:Packages:MTWB:analysisD2=1
        Variable/G root:Packages:MTWB:analysisSmooth=1
        Variable/G root:Packages:MTWB:analysisCandidate=1
        Variable/G root:Packages:MTWB:analysisBoth=0
        Variable/G root:Packages:MTWB:studioDirection=1
        Variable/G root:Packages:MTWB:studioD1=0
        Variable/G root:Packages:MTWB:studioD2=0
        Variable/G root:Packages:MTWB:studioSeparate=0
        Variable/G root:Packages:MTWB:studioSmooth=0
        Variable/G root:Packages:MTWB:studioArrows=1
        Variable/G root:Packages:MTWB:studioXT=200
        Variable/G root:Packages:MTWB:studioMinor=100
        Variable/G root:Packages:MTWB:studioXMin=0
        Variable/G root:Packages:MTWB:studioXMax=600
        Variable/G root:Packages:MTWB:studioYMin=NaN
        Variable/G root:Packages:MTWB:studioYMax=NaN
        Variable/G root:Packages:MTWB:studioYTick=0
        Variable/G root:Packages:MTWB:studioUnit=0
        Variable/G root:Packages:MTWB:studioK=0
        Variable/G root:Packages:MTWB:studioNorm=1
        Variable/G root:Packages:MTWB:studioScale=0.2
        Variable/G root:Packages:MTWB:studioRatio=4/3
        Variable/G root:Packages:MTWB:studioFont=4
        Variable/G root:Packages:MTWB:studioLine=1.4
        Variable/G root:Packages:MTWB:studioLegend=1
        String/G root:Packages:MTWB:studioName="MT comparison"
    endif
    MT21_Init()
    MT22_Init()
    Wave/T groups=root:Packages:MTWB:groups,ids=root:Packages:MTWB:ids
    SVAR folder=root:Packages:MTWB:folderPath
    Variable i
    for(i=0;i<numpnts(groups);i+=1)
        MT20_EnsureFolder(groups[i])
        Wave/Z settings=$(MTWB_Path(ids[i])+"analysisSettings")
        if(!WaveExists(settings))
            MT20_SaveSampleSettings(ids[i])
        endif
    endfor
    return 0
End

Function MT20_FolderIndex(path)
    String path
    Wave/T folders=root:Packages:MTWB:folders
    Variable i
    for(i=0;i<numpnts(folders);i+=1)
        if(cmpstr(folders[i],path)==0)
            return i
        endif
    endfor
    return -1
End

Function MT20_ValidPath(path)
    String path
    if(strlen(path)==0)
        return 1
    endif
    if(GrepString(path,"[;:\\\\]") || StringMatch(path,"/*") || StringMatch(path,"*/") || strsearch(path,"//",0)>=0)
        return 0
    endif
    Variable i
    String part
    for(i=0;i<ItemsInList(path,"/");i+=1)
        part=StringFromList(i,path,"/")
        if(strlen(TrimString(part))==0 || cmpstr(part,".")==0 || cmpstr(part,"..")==0)
            return 0
        endif
    endfor
    return 1
End

Function MT20_EnsureFolder(path)
    String path
    if(!MT20_ValidPath(path))
        return -1
    endif
    Wave/T folders=root:Packages:MTWB:folders
    String sub=""
    Variable i,n
    for(i=0;i<ItemsInList(path,"/");i+=1)
        sub+=SelectString(i>0,"","/")+StringFromList(i,path,"/")
        if(MT20_FolderIndex(sub)<0)
            n=numpnts(folders)
            InsertPoints n,1,folders
            folders[n]=sub
        endif
    endfor
    Sort folders,folders
    return 0
End

Function/S MT20_Parent(path)
    String path
    Variable i
    String result=""
    for(i=0;i<ItemsInList(path,"/")-1;i+=1)
        result+=SelectString(i>0,"","/")+StringFromList(i,path,"/")
    endfor
    return result
End

Function MT20_Within(path,parent)
    String path,parent
    return cmpstr(path,parent)==0 || (strlen(parent)>0 && strsearch(path,parent+"/",0)==0)
End

Function MT20_Relocate(oldPath,newPath)
    String oldPath,newPath
    if(!strlen(oldPath) || !strlen(newPath) || !MT20_ValidPath(newPath) || MT20_Within(newPath,oldPath) || MT20_FolderIndex(newPath)>=0)
        return -1
    endif
    Wave/T folders=root:Packages:MTWB:folders,groups=root:Packages:MTWB:groups
    SVAR folder=root:Packages:MTWB:folderPath
    Variable i
    String parent=MT20_Parent(newPath)
    if(strlen(parent) && MT20_FolderIndex(parent)<0)
        return -1
    endif
    for(i=0;i<numpnts(folders);i+=1)
        if(MT20_Within(folders[i],oldPath))
            folders[i]=MT20_Repath(folders[i],oldPath,newPath)
        endif
    endfor
    for(i=0;i<numpnts(groups);i+=1)
        if(MT20_Within(groups[i],oldPath))
            groups[i]=MT20_Repath(groups[i],oldPath,newPath)
        endif
    endfor
    if(MT20_Within(folder,oldPath))
        folder=MT20_Repath(folder,oldPath,newPath)
    endif
    Wave/T/Z collapsed=root:Packages:MTWB:collapsedFolders
    if(WaveExists(collapsed))
        for(i=0;i<numpnts(collapsed);i+=1)
            if(MT20_Within(collapsed[i],oldPath))
                collapsed[i]=MT20_Repath(collapsed[i],oldPath,newPath)
            endif
        endfor
    endif
    Sort folders,folders
    return 0
End

Function/S MT20_FolderChoices()
    Wave/T folders=root:Packages:MTWB:folders
    String choices="/;"
    Variable i
    for(i=0;i<numpnts(folders);i+=1)
        choices+=folders[i]+";"
    endfor
    return choices
End

Function MT20_Refresh()
    MT20_Init()
    Wave/T folders=root:Packages:MTWB:folders,groups=root:Packages:MTWB:groups,ids=root:Packages:MTWB:ids,labels=root:Packages:MTWB:labels
    SVAR folder=root:Packages:MTWB:folderPath,cur=root:Packages:MTWB:current,search=root:Packages:MTWB:searchText
    Make/O/T/N=(numpnts(folders)+1) root:Packages:MTWB:folderRows,root:Packages:MTWB:folderKeys
    Wave/T fr=root:Packages:MTWB:folderRows,fk=root:Packages:MTWB:folderKeys
    if(!WaveExists(root:Packages:MTWB:collapsedFolders))
        Make/O/T/N=0 root:Packages:MTWB:collapsedFolders
    endif
    Wave/T collapsed=root:Packages:MTWB:collapsedFolders
    fr[0]="ルート /";fk[0]=""
    Variable i,j,k,n=0,selected=0,visible=1,folderRow=0,hidden,children,closed
    String indent,mark
    for(i=0;i<numpnts(folders);i+=1)
        hidden=0;closed=0;children=0
        for(j=0;j<numpnts(collapsed);j+=1)
            if(cmpstr(collapsed[j],folders[i])==0)
                closed=1
            elseif(MT20_Within(folders[i],collapsed[j]))
                hidden=1
            endif
        endfor
        if(hidden)
            continue
        endif
        for(j=0;j<numpnts(folders);j+=1)
            if(i!=j && MT20_Within(folders[j],folders[i]))
                children=1
                break
            endif
        endfor
        indent=""
        for(j=1;j<ItemsInList(folders[i],"/");j+=1)
            indent+="    "
        endfor
        mark=SelectString(children,"└ ",SelectString(closed,"▼ ","▶ "))
        fr[visible]=indent+mark+StringFromList(ItemsInList(folders[i],"/")-1,folders[i],"/")
        fk[visible]=folders[i]
        if(cmpstr(folder,folders[i])==0)
            folderRow=visible
        endif
        visible+=1
    endfor
    Redimension/N=(visible) fr,fk
    Make/O/T/N=(3*numpnts(ids),3) root:Packages:MTWB:sampleRows
    Make/O/T/N=3 root:Packages:MTWB:sampleCols={"ID","試料名","解析"}
    Wave/T sr=root:Packages:MTWB:sampleRows
    Make/O/D/N=(3*numpnts(ids)) root:Packages:MTWB:sampleDirections
    Wave dirs=root:Packages:MTWB:sampleDirections
    for(i=0;i<numpnts(ids);i+=1)
        if(cmpstr(groups[i],folder)!=0 && !strlen(search))
            continue
        endif
        if(strlen(search) && strsearch(LowerStr(labels[i]+" "+ids[i]+" "+groups[i]),LowerStr(search),0)<0)
            continue
        endif
        Wave/T status=$(MTWB_Path(ids[i])+"candidateStatus")
        Variable accepted=0
        for(k=0;k<numpnts(status);k+=1)
            accepted+=cmpstr(status[k],"Accepted")==0
        endfor
        sr[n][0]=ids[i];sr[n][1]=labels[i];sr[n][2]=SelectString(accepted>0,"未確定",num2istr(accepted)+"点採用")
        dirs[n]=0
        if(cmpstr(cur,ids[i])==0)
            selected=n
        endif
        n+=1
        Variable d
        for(d=1;d>=-1;d-=2)
            Wave/Z wt=$(MTWB_Path(ids[i])+SelectString(d==1,"Cooling:rawT","Heating:rawT"))
            if(!WaveExists(wt))
                continue
            endif
            sr[n][0]=ids[i];sr[n][1]=SelectString(d==1,"    └ 降温","    ├ 昇温");sr[n][2]=SelectString(numpnts(wt)>0,"データなし",num2istr(numpnts(wt))+" 点")
            dirs[n]=d
            n+=1
        endfor
    endfor
    Redimension/N=(n,3) sr
    Redimension/N=(n) dirs
    if(n>0)
        cur=sr[selected][0]
    else
        cur=""
    endif
    if(WinType("MT20_Manager")==7)
        ListBox folderList,win=MT20_Manager,selRow=folderRow
        ListBox sampleList,win=MT20_Manager,selRow=SelectNumber(n>0,-1,selected)
    endif
    return n
End

Function MT20_ManagerList(la) : ListBoxControl
    STRUCT WMListboxAction &la
    if(la.eventCode!=4 && la.eventCode!=3 && la.eventCode!=5)
        return 0
    endif
    SVAR folder=root:Packages:MTWB:folderPath,cur=root:Packages:MTWB:current,search=root:Packages:MTWB:searchText
    Wave/T fk=root:Packages:MTWB:folderKeys,sr=root:Packages:MTWB:sampleRows
    if(cmpstr(la.ctrlName,"folderList")==0 && la.row>=0 && la.row<numpnts(fk))
        folder=fk[la.row];search=""
        if(la.eventCode==3 && strlen(folder))
            MT20_ToggleFolder(folder)
        endif
        MT20_Refresh()
    elseif(cmpstr(la.ctrlName,"sampleList")==0 && la.row>=0 && la.row<DimSize(sr,0))
        cur=sr[la.row][0]
        Wave dirs=root:Packages:MTWB:sampleDirections
        Variable/G root:Packages:MTWB:analysisDir=dirs[la.row]
        if(la.eventCode==3)
            MT20_Analysis()
        endif
    endif
    return 0
End

Function MT20_ImportOne()
    MT20_Init()
    SVAR folder=root:Packages:MTWB:folderPath
    String labelText="",path=""
    Variable mode=1,tcol=1,mcol=2,mass=0,kelv=1
    Prompt labelText,"試料名（空欄ならファイル名）"
    Prompt mode,"測定形式",popup,"VSM;CSV"
    Prompt tcol,"CSV温度列"
    Prompt mcol,"CSV磁化列"
    Prompt mass,"試料質量 g（VSMはヘッダ優先）"
    Prompt kelv,"温度単位",popup,"℃;K"
    DoPrompt "測定ファイルの形式",mode,tcol,mcol,mass,kelv
    if(V_flag)
        return -1
    endif
    String id=MTWB_Import(path,folder,mode-1,tcol,mcol,mass,kelv-1)
    if(!strlen(id))
        DoAlert 0,"読み込みが中止されたか、形式が不正です。"
        return -1
    endif
    Wave/T labels=root:Packages:MTWB:labels
    if(strlen(labelText))
        labels[numpnts(labels)-1]=labelText
    endif
    SVAR cur=root:Packages:MTWB:current
    cur=id
    MT21_Name(id,1)
    MT20_Refresh()
    return 0
End

Function MT20_ManagerButton(ba) : ButtonControl
    STRUCT WMButtonAction &ba
    if(ba.eventCode!=2)
        return 0
    endif
    SVAR folder=root:Packages:MTWB:folderPath,cur=root:Packages:MTWB:current,search=root:Packages:MTWB:searchText
    Wave/T groups=root:Packages:MTWB:groups,ids=root:Packages:MTWB:ids,folders=root:Packages:MTWB:folders
    String name="",choices,path,old
    Variable pick=1,i,rc=0
    strswitch(ba.ctrlName)
        case "folderNew":
            Prompt name,"新規フォルダ名"
            DoPrompt "現在のフォルダの下に作成",name
            if(!V_flag && strlen(name) && strsearch(name,"/",0)<0)
                path=folder+SelectString(strlen(folder)>0,"","/")+name
                rc=MT20_EnsureFolder(path)
                if(rc==0)
                    folder=path
                endif
            endif
            break
        case "folderRename":
            if(strlen(folder))
                old=folder
                name=StringFromList(ItemsInList(old,"/")-1,old,"/")
                Prompt name,"新しい名前"
                DoPrompt "フォルダ名変更",name
                if(!V_flag && strlen(name) && strsearch(name,"/",0)<0)
                    path=MT20_Parent(old)
                    rc=MT20_Relocate(old,path+SelectString(strlen(path)>0,"","/")+name)
                endif
            endif
            break
        case "folderMove":
            if(strlen(folder))
                old=folder;choices=MT20_FolderChoices()
                Prompt pick,"移動先フォルダ",popup,choices
                DoPrompt "フォルダを移動（子フォルダも移動）",pick
                if(!V_flag)
                    path=SelectString(pick==1,StringFromList(pick-1,choices),"")
                    name=StringFromList(ItemsInList(old,"/")-1,old,"/")
                    rc=MT20_Relocate(old,path+SelectString(strlen(path)>0,"","/")+name)
                endif
            endif
            break
        case "sampleMove":
            if(strlen(cur))
                choices=MT20_FolderChoices()
                Prompt pick,"移動先",popup,choices
                DoPrompt "試料を移動",pick
                if(!V_flag)
                    path=SelectString(pick==1,StringFromList(pick-1,choices),"")
                    for(i=0;i<numpnts(ids);i+=1)
                        if(cmpstr(cur,ids[i])==0)
                            groups[i]=path
                        endif
                    endfor
                    folder=path
                endif
            endif
            break
        case "folderUp":
            folder=MT20_Parent(folder);search=""
            break
        case "find":
            name=search
            Prompt name,"試料名、ID、フォルダ"
            DoPrompt "全フォルダから検索（空欄で解除）",name
            if(!V_flag)
                search=name
            endif
            break
        case "add":
            MT20_ImportOne()
            break
        case "info":
            if(strlen(cur))
                MT21_Name(cur,1)
                MTWB_Metadata(cur)
            endif
            break
        case "analyze":
            MT20_Analysis()
            break
        case "studio":
            MT20_Studio()
            break
    endswitch
    if(rc<0)
        DoAlert 0,"無効な名前・移動先、または同名フォルダです。"
    endif
    MT20_Refresh()
    return 0
End

Function MTWB_Open()
    MT20_Init()
    SVAR/Z search=root:Packages:MTWB:searchText
    if(!SVAR_Exists(search))
        String/G root:Packages:MTWB:searchText=""
    endif
    SVAR folder=root:Packages:MTWB:folderPath
    Wave/T groups=root:Packages:MTWB:groups
    if(!strlen(folder) && numpnts(groups)>0 && WinType("MT20_Manager")==0)
        folder=groups[0]
    endif
    MT20_Refresh()
    DoWindow/K MT20_Manager
    NewPanel/N=MT20_Manager/W=(20,30,760,400) as "MT v0.2.4 - データ管理"
    TitleBox head,pos={12,8},title="1  試料の登録・管理",frame=0,fSize=16
    ListBox folderList,pos={12,34},size={220,222},listWave=root:Packages:MTWB:folderRows,mode=1,proc=MT20_ManagerList
    ListBox sampleList,pos={242,34},size={486,222},listWave=root:Packages:MTWB:sampleRows,titleWave=root:Packages:MTWB:sampleCols,mode=1,widths={45,350,90},proc=MT20_ManagerList
    SetVariable pathView,pos={12,263},size={716,20},title="フォルダ",value=root:Packages:MTWB:folderPath,noedit=1
    Button folderNew,pos={12,292},size={105,25},title="フォルダ作成",proc=MT20_ManagerButton
    Button folderRename,pos={122,292},size={105,25},title="名前変更",proc=MT20_ManagerButton
    Button folderMove,pos={232,292},size={105,25},title="フォルダ移動",proc=MT20_ManagerButton
    Button folderUp,pos={342,292},size={105,25},title="親フォルダへ",proc=MT20_ManagerButton
    Button sampleMove,pos={452,292},size={105,25},title="試料を移動",proc=MT20_ManagerButton
    Button find,pos={562,292},size={166,25},title="全フォルダから検索",proc=MT20_ManagerButton
    Button add,pos={12,327},size={175,25},title="＋ 測定データ登録",proc=MT20_ManagerButton
    Button info,pos={192,327},size={175,25},title="試料情報編集",proc=MT20_ManagerButton
    Button analyze,pos={372,327},size={175,25},title="2  データ編集",proc=MT20_ManagerButton
    Button studio,pos={552,327},size={176,25},title="3  グラフ作成",proc=MT20_ManagerButton
    MT20_Refresh()
    MT024_Attach("MT20_Manager")
    return 0
End
// Rank local extrema and zero crossings, retain accepted/rejected records.
Function MT20_Detect(id)
    String id
    String b=MTWB_Path(id),suffix,method
    Wave ct=$(b+"candidateT"),cb=$(b+"candidateBranch"),cs=$(b+"candidateScore")
    Wave/T ck=$(b+"candidateKind"),cm=$(b+"candidateMethod"),st=$(b+"candidateStatus")
    NVAR lo=root:Packages:MTWB:minT,hi=root:Packages:MTWB:maxT,pr=root:Packages:MTWB:depth,dist=root:Packages:MTWB:distance,k=root:Packages:MTWB:tempK
    Variable i,j,dir,n,best,sc,t,rank,near,scale1,scale2,score1,score2
    for(i=numpnts(ct)-1;i>=0;i-=1)
        if(cmpstr(st[i],"Pending")==0)
            DeletePoints i,1,ct,cb,cs,ck,cm,st
        endif
    endfor
    for(dir=1;dir>=-1;dir-=2)
        suffix=SelectString(dir==1,"C","H")
        Wave x=$(b+"gridT"+suffix),d1=$(b+"d1"+suffix),d2=$(b+"d2"+suffix)
        n=numpnts(x)
        if(n<5)
            continue
        endif
        scale1=0;scale2=0
        for(i=2;i<n-2;i+=1)
            t=x[i]-273.15*k
            if(t>=lo && t<=hi)
                if(numtype(d1[i])==0)
                    scale1=max(scale1,abs(d1[i]))
                endif
                if(numtype(d2[i])==0)
                    scale2=max(scale2,abs(d2[i]))
                endif
            endif
        endfor
        Make/FREE/D/N=(n) scores=0
        Make/FREE/T/N=(n) evidence=""
        for(i=2;i<n-2;i+=1)
            t=x[i]-273.15*k
            if(t<lo || t>hi || numtype(d1[i-1]+d1[i]+d1[i+1]+d2[i-1]+d2[i]+d2[i+1])!=0)
                continue
            endif
            score1=0;score2=0
            if(scale1>0 && abs(d1[i])>=abs(d1[i-1]) && abs(d1[i])>abs(d1[i+1]))
                score1=abs(d1[i])/scale1
                evidence[i]="dM/dT extremum"
            endif
            if(scale2>0 && abs(d2[i])>=abs(d2[i-1]) && abs(d2[i])>abs(d2[i+1]))
                score2=abs(d2[i])/scale2
                evidence[i]+=SelectString(strlen(evidence[i]),"","; ")+"d2M/dT2 extremum"
            endif
            if(scale1>0 && d2[i-1]*d2[i+1]<0)
                score1=max(score1,0.9*abs(d1[i])/scale1)
                evidence[i]+=SelectString(strlen(evidence[i]),"","; ")+"d2 zero crossing"
            endif
            scores[i]=max(score1,score2)
        endfor
        for(rank=0;rank<6;rank+=1)
            best=-1;sc=pr
            for(i=2;i<n-2;i+=1)
                if(scores[i]<=sc)
                    continue
                endif
                t=x[i]-273.15*k;near=0
                for(j=0;j<numpnts(ct);j+=1)
                    if(cb[j]==dir && abs(ct[j]-t)<dist)
                        near=1
                    endif
                endfor
                if(!near)
                    sc=scores[i];best=i
                endif
            endfor
            if(best<0)
                break
            endif
            MTWB_AddCandidate(id,x[best]-273.15*k,dir,evidence[best],sc)
            scores[best]=0
        endfor
    endfor
    return numpnts(ct)
End

Function MT20_AnalyzeSettings()
    NVAR pct=root:Packages:MTWB:sgPercent,dt=root:Packages:MTWB:step,lo=root:Packages:MTWB:minT,hi=root:Packages:MTWB:maxT,pr=root:Packages:MTWB:depth,dist=root:Packages:MTWB:distance,ord=root:Packages:MTWB:sgOrder,method=root:Packages:MTWB:smoothMethod
    Variable p0=pct,d0=dt,l0=lo,h0=hi,s0=pr,sep=dist
    Prompt p0,"SG窓幅（各区間の点数 %）"
    Prompt d0,"等間隔グリッド ℃"
    Prompt l0,"探索最低温度 ℃"
    Prompt h0,"探索最高温度 ℃"
    Prompt s0,"候補しきい値 0～1"
    Prompt sep,"候補間隔 ℃"
    DoPrompt "SG 3次・直接微分設定",p0,d0,l0,h0,s0,sep
    if(V_flag || p0<=0 || p0>100 || d0<=0 || h0<=l0 || s0<0 || s0>1 || sep<=0)
        return -1
    endif
    pct=p0;dt=d0;lo=l0;hi=h0;pr=s0;dist=sep;ord=3;method=0
    return 0
End

Function MT20_AnalysisPlot(id,dir)
    String id
    Variable dir
    String b=MTWB_Path(id),suf=SelectString(dir==1,"C","H"),win="MT20_AnalysisPanel#MTGraph",leg=""
    NVAR show1=root:Packages:MTWB:analysisD1,show2=root:Packages:MTWB:analysisD2,sm=root:Packages:MTWB:analysisSmooth,showCand=root:Packages:MTWB:analysisCandidate
    Wave x=$(b+"plotT"),y=$(b+SelectString(dir==1,"coolM","heatM")),gx=$(b+"gridT"+suf),d1=$(b+"d1"+suf),d2=$(b+"d2"+suf),sy=$(b+"sg"+suf)
    NVAR k=root:Packages:MTWB:analysisK
    WaveStats/Q y
    if(WinType("MT20_AnalysisPanel")!=7)
        return 0
    endif
    KillWindow/Z $win
    if(V_npnts<2)
        TitleBox branchTitle,win=MT20_AnalysisPanel,title=SelectString(dir==1,"降温：データなし","昇温：データなし")
        return 0
    endif
    Display/HOST=MT20_AnalysisPanel/N=MTGraph/W=(12,100,550,475) y vs x
    String tr=StringFromList(0,TraceNameList(win,";",1))
    ModifyGraph/W=$win rgb($tr)=(SelectNumber(dir==1,0,55000),0,SelectNumber(dir==1,55000,0)),lSize($tr)=1.4
    leg="\\s("+tr+") "+SelectString(dir==1,"Cooling","Heating")
    if(sm && numpnts(sy)>2)
        AppendToGraph/W=$win sy vs gx
        tr=StringFromList(1,TraceNameList(win,";",1))
        ModifyGraph/W=$win rgb($tr)=(20000,20000,20000),lStyle($tr)=3
        leg+="\r\\s("+tr+") SG"
    endif
    Variable j,n
    for(j=1;j<=2;j+=1)
        if((j==1&&!show1)||(j==2&&!show2))
            continue
        endif
        Wave src=$(b+SelectString(j==1,"d2","d1")+suf)
        WaveStats/Q src
        Variable scale=max(abs(V_min),abs(V_max))
        if(V_npnts<2 || numtype(scale)!=0 || scale<=0)
            continue
        endif
        Duplicate/O src,$(b+"analysisD"+num2istr(j)+suf)
        Wave dy=$(b+"analysisD"+num2istr(j)+suf)
        dy=0.2*src[p]/scale
        AppendToGraph/W=$win/R dy vs gx
        n=ItemsInList(TraceNameList(win,";",1))-1
        tr=StringFromList(n,TraceNameList(win,";",1))
        ModifyGraph/W=$win rgb($tr)=(SelectNumber(j==1,40000,0),SelectNumber(j==1,0,40000),30000),lStyle($tr)=2
        leg+="\r\\s("+tr+") "+SelectString(j==1,"d2M/dT2","dM/dT")
    endfor
    ModifyGraph/W=$win gFont="Times New Roman",gfRelSize=4,mirror(bottom)=1,standoff=0,tick=2,minor=0,axThick=1.5,width=0,height=0
    ModifyGraph/W=$win manTick(bottom)={0,200,0,0},minor(bottom)=1,manMinor(bottom)={1,0},btLen(bottom)=15,stLen(bottom)=7.5
    Label/W=$win bottom SelectString(k,"Temperature (°C)","Temperature (K)")
    MT024_Layout("MT20_AnalysisPanel")
    MT22_Font(win,1)
    Label/W=$win left "Magnetic moment (emu)"
    WaveStats/Q x
    Variable tx0=min(273.15*k,100*floor((V_min-273.15*k)/100)+273.15*k),tx1=max(600+273.15*k,100*ceil((V_max-273.15*k)/100)+273.15*k)
    SetAxis/W=$win bottom tx0,tx1
    WaveStats/Q y
    Variable ymn=V_min,ymx=V_max,ys=max(V_max-V_min,abs(V_max)*0.001+1e-12)
    SetAxis/W=$win left ymn-0.16*ys,ymx+0.10*ys
    DoUpdate
    if(show1||show2)
        if(WhichListItem("right",AxisList(win))>=0)
            Label/W=$win right "Scaled derivatives"
            SetAxis/W=$win right -0.25,0.25
        endif
    endif
    Legend/W=$win/C/N=MTLegend/J/F=0/A=RT leg
    TitleBox branchTitle,win=MT20_AnalysisPanel,title=SelectString(dir==1,"降温","昇温")
    MTWB_Arrows(win,id,dir)
    MT21_SelectedArrow(win,id,dir)
    if(showCand)
        Wave ct=$(b+"candidateT"),cb=$(b+"candidateBranch")
        Wave/T st=$(b+"candidateStatus")
        GetAxis/W=$win/Q left
        Variable y0=V_min,y1=V_max,i
        for(i=0;i<numpnts(ct);i+=1)
            if(cb[i]==dir && cmpstr(st[i],"Pending")==0)
                SetDrawEnv/W=$win xcoord=bottom,ycoord=left,dash=3,linefgc=(38000,38000,38000)
                DrawLine/W=$win ct[i]+273.15*k,y0,ct[i]+273.15*k,y1
            endif
        endfor
    endif
    return 1
End

Function MT20_CandidateRows()
    SVAR id=root:Packages:MTWB:analysisID
    if(!strlen(id))
        return -1
    endif
    String b=MTWB_Path(id)
    Wave ct=$(b+"candidateT"),cb=$(b+"candidateBranch"),cs=$(b+"candidateScore")
    Wave/T ck=$(b+"candidateKind"),cm=$(b+"candidateMethod"),st=$(b+"candidateStatus")
    Make/O/T/N=(numpnts(ct),5) root:Packages:MTWB:candRows
    Make/O/T/N=5 root:Packages:MTWB:candCols={"温度 ℃","方向","種類","状態","根拠"}
    Wave/T rows=root:Packages:MTWB:candRows
    NVAR ak=root:Packages:MTWB:analysisK
    Wave/T cols=root:Packages:MTWB:candCols
    cols[0]=SelectString(ak,"温度 ℃","温度 K")
    rows[][0]=num2str(ak ? round(ct[p]+273.15) : ct[p]);rows[][1]=SelectString(cb[p]==1,"降温","昇温");rows[][2]=ck[p];rows[][3]=SelectString(cmpstr(st[p],"Accepted")==0,SelectString(cmpstr(st[p],"Rejected")==0,"保留","却下"),"採用");rows[][4]=cm[p]
    return 0
End

Function MT20_AnalysisRedraw()
    SVAR id=root:Packages:MTWB:analysisID
    if(!strlen(id))
        return -1
    endif
    NVAR units=root:Packages:MTWB:units,k=root:Packages:MTWB:tempK
    NVAR ak=root:Packages:MTWB:analysisK
    units=0;k=ak
    MT20_LoadSampleSettings(id)
    MTWB_Process(id)
    NVAR ad=root:Packages:MTWB:analysisDir
    MT20_AnalysisPlot(id,SelectNumber(ad==-1,1,-1))
    MT20_CandidateRows()
    return 0
End

Function MT20_EditRow(row)
    Variable row
    SVAR id=root:Packages:MTWB:analysisID
    String b=MTWB_Path(id)
    Wave ct=$(b+"candidateT"),cb=$(b+"candidateBranch")
    Wave/T ck=$(b+"candidateKind"),st=$(b+"candidateStatus"),cm=$(b+"candidateMethod")
    if(row<0 || row>=numpnts(ct))
        return -1
    endif
    Wave/Z prev=$(b+"originalCandidateT")
    if(!WaveExists(prev))
        Duplicate/O ct,$(b+"originalCandidateT")
    endif
    Variable t=ct[row],kind=WhichListItem(ck[row],"Tc;Tn;T")+1,stat=WhichListItem(st[row],"Accepted;Pending;Rejected")+1,dir=SelectNumber(cb[row]==1,2,1)
    kind=max(1,kind);stat=max(1,stat)
    Prompt t,"転移温度 ℃"
    Prompt kind,"種類",popup,"Tc;Tn;その他"
    Prompt stat,"状態",popup,"採用;保留;却下"
    Prompt dir,"方向",popup,"昇温;降温"
    DoPrompt "転移点を編集",t,kind,stat,dir
    if(V_flag || numtype(t)!=0)
        return -1
    endif
    MT20_BackupCandidates(id)
    cm[row]=cm[row]+SelectString(abs(t-ct[row])>1e-9,""," [edited from "+num2str(ct[row])+" C]")
    ct[row]=t;ck[row]=StringFromList(kind-1,"Tc;Tn;T");st[row]=StringFromList(stat-1,"Accepted;Pending;Rejected");cb[row]=SelectNumber(dir==1,-1,1)
    MT20_AnalysisRedraw()
    return 0
End

Function MT20_CandidateClick(la) : ListBoxControl
    STRUCT WMListboxAction &la
    if(la.row<0)
        return 0
    endif
    if(la.eventCode==3)
        MT20_EditRow(la.row)
    elseif(la.eventCode==4)
        Variable/G root:Packages:MTWB:selectedCandidate=la.row
        SVAR id=root:Packages:MTWB:analysisID
        Wave cb=$(MTWB_Path(id)+"candidateBranch")
        if(la.row<numpnts(cb))
            Variable/G root:Packages:MTWB:analysisDir=cb[la.row]
            MT20_AnalysisRedraw()
        endif
    endif
    return 0
End

Function MT20_AnalysisButton(ba) : ButtonControl
    STRUCT WMButtonAction &ba
    if(ba.eventCode!=2)
        return 0
    endif
    SVAR id=root:Packages:MTWB:analysisID
    if(!strlen(id))
        return -1
    endif
    strswitch(ba.ctrlName)
        case "kelvin":
            NVAR ak=root:Packages:MTWB:analysisK
            ak=1-ak
            break
        case "fontSize":
            MT22_FontDialog(1)
            break
        case "undo":
            MT20_UndoCandidates(id)
            break
        case "detect":
            Variable/G root:Packages:MTWB:selectedCandidate=-1
            MT20_BackupCandidates(id)
            MT20_AnalysisRedraw()
            MT20_Detect(id)
            break
        case "conditions":
            MT20_AnalyzeSettings()
            MT20_SaveSampleSettings(id)
            MT20_AnalysisRedraw()
            MT20_Detect(id)
            break
        case "edit":
            ControlInfo/W=MT20_AnalysisPanel candidates
            MT20_EditRow(V_Value)
            break
        case "manual":
            MT20_BackupCandidates(id)
            MTWB_Manual(id)
            break
        case "tangent":
            SVAR cur=root:Packages:MTWB:current
            cur=id
            MT20_BackupCandidates(id)
            MTWB_TangentDialog()
            break
        case "studio":
            MT20_Studio()
            return 0
        case "heat":
            Variable/G root:Packages:MTWB:analysisDir=1
            MT20_AnalysisRedraw()
            return 0
        case "cool":
            Variable/G root:Packages:MTWB:analysisDir=-1
            MT20_AnalysisRedraw()
            return 0
        case "overlay":
            MT20_AnalysisOverlay(id)
            return 0
    endswitch
    MT20_AnalysisRedraw()
    return 0
End

Function MT20_AnalysisCheck(ca) : CheckBoxControl
    STRUCT WMCheckboxAction &ca
    if(ca.eventCode==2)
        MT20_AnalysisRedraw()
    endif
    return 0
End

Function MT20_Analysis()
    MT20_Init()
    SVAR id=root:Packages:MTWB:analysisID,cur=root:Packages:MTWB:current
    id=cur
    if(!strlen(id))
        DoAlert 0,"データ管理で試料を選択してください。"
        return -1
    endif
    MT20_LoadSampleSettings(id)
    Variable/G root:Packages:MTWB:selectedCandidate=-1
    MT20_AnalysisRedraw()
    MT20_Detect(id)
    MT20_CandidateRows()
    DoWindow/K MT20_AnalysisPanel
    NewPanel/N=MT20_AnalysisPanel/W=(15,25,1060,535) as "2 データ編集 - "+id
    TitleBox head,pos={12,9},title="2  データ編集: "+MT21_Label(id),frame=0,fSize=16
    Button heat,pos={562,35},size={155,25},title="昇温グラフ",proc=MT20_AnalysisButton
    Button cool,pos={730,35},size={155,25},title="降温グラフ",proc=MT20_AnalysisButton
    Button overlay,pos={898,35},size={155,25},title="重ね描き",proc=MT20_AnalysisButton
    CheckBox sg,pos={562,70},title="SG平滑化",variable=root:Packages:MTWB:analysisSmooth,proc=MT20_AnalysisCheck
    CheckBox first,pos={685,70},title="一次微分",variable=root:Packages:MTWB:analysisD1,proc=MT20_AnalysisCheck
    CheckBox second,pos={802,70},title="二次微分",variable=root:Packages:MTWB:analysisD2,proc=MT20_AnalysisCheck
    CheckBox proposed,pos={920,70},title="候補線",variable=root:Packages:MTWB:analysisCandidate,proc=MT20_AnalysisCheck
    ListBox candidates,pos={562,96},size={491,195},listWave=root:Packages:MTWB:candRows,titleWave=root:Packages:MTWB:candCols,mode=1,widths={65,48,50,80,248},proc=MT20_CandidateClick
    Button conditions,pos={562,305},size={155,25},title="SG解析条件",proc=MT20_AnalysisButton
    Button detect,pos={730,305},size={155,25},title="候補を再検出",proc=MT20_AnalysisButton
    Button edit,pos={898,305},size={155,25},title="選択点を編集・採用",proc=MT20_AnalysisButton
    Button manual,pos={562,340},size={155,25},title="転移点を手動追加",proc=MT20_AnalysisButton
    Button tangent,pos={730,340},size={155,25},title="接線交点法",proc=MT20_AnalysisButton
    Button studio,pos={898,340},size={155,25},title="作図スタジオ",proc=MT20_AnalysisButton
    Button undo,pos={562,375},size={155,25},title="元に戻す／やり直す",proc=MT20_AnalysisButton
    Button kelvin,pos={730,375},size={155,25},title="℃ / K 切替",proc=MT20_AnalysisButton
    Button fontSize,pos={898,375},size={155,25},title="文字サイズ設定",proc=MT20_AnalysisButton
    TitleBox branchTitle,pos={12,72},title="昇温",frame=0,fSize=14
    MT20_AnalysisRedraw()
    MT024_Attach("MT20_AnalysisPanel")
    return 0
End
// Publication workspace uses independent snapshot waves; changing analysis never mutates a saved graph.
Function MT20_StudioInit()
    MT20_Init()
    Wave/T ids=root:Packages:MTWB:ids,labels=root:Packages:MTWB:labels
    Wave/T/Z selected=root:Packages:MTWB:studioIds
    if(!WaveExists(selected))
        Make/O/T/N=0 root:Packages:MTWB:studioIds,root:Packages:MTWB:studioLabels
        Make/O/D/N=0 root:Packages:MTWB:studioColors
        Make/O/T/N=0 root:Packages:MTWB:projectNames
        Variable/G root:Packages:MTWB:projectSerial=0
        String/G root:Packages:MTWB:projectID="P0"
        NewDataFolder/O root:Packages:MTWB:Projects
        SVAR cur=root:Packages:MTWB:current
        if(strlen(cur))
            MT20_StudioAdd(cur)
        endif
    endif
    return 0
End

Function MT20_StudioAdd(id)
    String id
    Wave/T ids=root:Packages:MTWB:ids,labels=root:Packages:MTWB:labels,sel=root:Packages:MTWB:studioIds,names=root:Packages:MTWB:studioLabels
    Wave colors=root:Packages:MTWB:studioColors
    Variable i,n=numpnts(sel)
    for(i=0;i<n;i+=1)
        if(cmpstr(sel[i],id)==0)
            return 0
        endif
    endfor
    for(i=0;i<numpnts(ids);i+=1)
        if(cmpstr(ids[i],id)==0)
            InsertPoints n,1,sel,names,colors
            sel[n]=id;names[n]=MT21_Legend(labels[i]);colors[n]=mod(n,6)
            return 0
        endif
    endfor
    return -1
End

Function MT20_StudioRefresh()
    Wave/T ids=root:Packages:MTWB:ids,labels=root:Packages:MTWB:labels,groups=root:Packages:MTWB:groups,sel=root:Packages:MTWB:studioIds,names=root:Packages:MTWB:studioLabels
    Make/O/T/N=(numpnts(ids),3) root:Packages:MTWB:availableRows
    Make/O/T/N=(numpnts(sel),2) root:Packages:MTWB:studioRows
    Wave/T avail=root:Packages:MTWB:availableRows,rows=root:Packages:MTWB:studioRows
    avail[][0]=ids[p];avail[][1]=labels[p];avail[][2]=groups[p]
    rows[][0]=sel[p];rows[][1]=MT21_Legend(names[p])
    Make/O/T/N=3 root:Packages:MTWB:availCols={"ID","試料","フォルダ"}
    Make/O/T/N=2 root:Packages:MTWB:studioCols={"ID","凡例"}
    return 0
End

Function MT20_Color(index,channel)
    Variable index,channel
    Make/FREE/D/N=18 rgb={55000,0,0,0,0,55000,0,40000,0,0,0,0,45000,22500,0,0,35000,35000}
    return rgb[3*mod(index,6)+channel]
End

Function MT20_StudioStyle()
    NVAR ratio=root:Packages:MTWB:studioRatio,f=root:Packages:MTWB:studioFont,l=root:Packages:MTWB:studioLine,legendPos=root:Packages:MTWB:studioLegend,yt=root:Packages:MTWB:studioYTick
    String r=MTWB_RatioText(ratio)
    Variable fv=f,lv=l,lg=legendPos,y=yt+1
    Prompt r,"横:縦（例 1:2）"
    Prompt fv,"自動拡縮時の文字倍率 %"
    Prompt lv,"線幅"
    Prompt lg,"凡例位置",popup,"右上;左上;右下;左下;非表示"
    Prompt y,"縦軸目盛り",popup,"なし;あり"
    DoPrompt "作図書式",r,fv,lv,lg,y
    if(V_flag)
        return -1
    endif
    Variable v=MTWB_ParseRatio(r)
    if(numtype(v)!=0 || fv<=0 || lv<=0)
        DoAlert 0,"設定値を確認してください。"
        return -1
    endif
    ratio=v;f=fv;l=lv;legendPos=lg;yt=y-1
    return 0
End

Function MT20_StudioAxes()
    NVAR xmin=root:Packages:MTWB:studioXMin,xmax=root:Packages:MTWB:studioXMax,ymin=root:Packages:MTWB:studioYMin,ymax=root:Packages:MTWB:studioYMax,major=root:Packages:MTWB:studioXT,minor=root:Packages:MTWB:studioMinor,k=root:Packages:MTWB:studioK
    Variable x0=xmin,x1=xmax,y0=ymin,y1=ymax,m=major,mi=minor,kv=k+1,auto=1
    Prompt auto,"範囲",popup,"横軸固定（縦軸は下記）;全自動"
    Prompt x0,"横軸下限（℃、K表示時は変換）"
    Prompt x1,"横軸上限（℃）"
    Prompt y0,"縦軸下限（NaN=自動）"
    Prompt y1,"縦軸上限（NaN=自動）"
    Prompt m,"主目盛り間隔（0=自動）"
    Prompt mi,"副目盛り間隔（0=なし）"
    Prompt kv,"温度単位",popup,"℃;K"
    DoPrompt "軸範囲と目盛り",auto,x0,x1,y0,y1,m,mi,kv
    if(V_flag || (auto==1 && (numtype(x0+x1)!=0 || x1<=x0)) || m<0 || mi<0 || (mi>0 && (m<=mi || abs(m/mi-round(m/mi))>1e-6)) || (numtype(y0+y1)==0 && y0>=y1))
        return -1
    endif
    xmin=SelectNumber(auto==1,NaN,x0);xmax=SelectNumber(auto==1,NaN,x1);ymin=SelectNumber(auto==1,NaN,y0);ymax=SelectNumber(auto==1,NaN,y1);major=m;minor=mi;k=kv-1
    return 0
End

Function MT20_StudioUnits()
    NVAR u=root:Packages:MTWB:studioUnit,n=root:Packages:MTWB:studioNorm,sc=root:Packages:MTWB:studioScale
    Variable uv=u+1,nv=n,sv=sc
    Prompt uv,"磁化単位",popup,"emu;emu/g;規格化（arb. units）"
    Prompt nv,"規格化基準",popup,"最大絶対値;初期値"
    Prompt sv,"微分表示倍率"
    DoPrompt "磁化・微分の表示",uv,nv,sv
    if(V_flag || sv<=0)
        return -1
    endif
    u=uv-1;n=nv;sc=sv
    return 0
End

Function MT20_StudioDraw()
    MT20_StudioInit()
    Wave/T sel=root:Packages:MTWB:studioIds,names=root:Packages:MTWB:studioLabels
    Wave colors=root:Packages:MTWB:studioColors
    SVAR project=root:Packages:MTWB:projectID,pname=root:Packages:MTWB:studioName
    NVAR direction=root:Packages:MTWB:studioDirection,show1=root:Packages:MTWB:studioD1,show2=root:Packages:MTWB:studioD2,sm=root:Packages:MTWB:studioSmooth,ar=root:Packages:MTWB:studioArrows
    NVAR ratio=root:Packages:MTWB:studioRatio,f=root:Packages:MTWB:studioFont,l=root:Packages:MTWB:studioLine,legendPos=root:Packages:MTWB:studioLegend,yt=root:Packages:MTWB:studioYTick,sc=root:Packages:MTWB:studioScale,u=root:Packages:MTWB:studioUnit,norm=root:Packages:MTWB:studioNorm,k=root:Packages:MTWB:studioK
    NVAR xmin=root:Packages:MTWB:studioXMin,xmax=root:Packages:MTWB:studioXMax,ymin=root:Packages:MTWB:studioYMin,ymax=root:Packages:MTWB:studioYMax,major=root:Packages:MTWB:studioXT,mi=root:Packages:MTWB:studioMinor
    NVAR separate=root:Packages:MTWB:studioSeparate
    String derivWin="MT20_Derivative_"+project
    String win="MT20_Figure_"+project,base="root:Packages:MTWB:Projects:"+project+":",b,suf,leg="",dLeg="",tr,pre
    NewDataFolder/O $(RemoveEnding(base,":"))
    DoWindow/K $win
    DoWindow/K $derivWin
    Variable dCount=0
    Variable i,j,dir,count=0,scale,ds,n,r,g,blue,lowY=Inf,highY=-Inf,pt
    for(i=0;i<numpnts(sel);i+=1)
        b=MTWB_Path(sel[i])
        Wave/Z raw=$(b+"rawM")
        if(!WaveExists(raw))
            continue
        endif
        NVAR legacyUnits=root:Packages:MTWB:units,legacyK=root:Packages:MTWB:tempK
        legacyUnits=0;legacyK=0
        MT20_LoadSampleSettings(sel[i])
        MTWB_Process(sel[i])
        Wave pm=$(b+"plotM")
        NVAR mass=$(b+"massG")
        scale=1
        if(u==1)
            if(mass<=0)
                Print "Missing mass: ",sel[i]
                continue
            endif
            scale=mass
        elseif(u==2)
            WaveStats/Q pm
            scale=SelectNumber(norm==1,abs(pm[0]),max(abs(V_min),abs(V_max)))
            if(scale<=0 || numtype(scale)!=0)
                continue
            endif
        endif
        r=MT20_Color(colors[i],0);g=MT20_Color(colors[i],1);blue=MT20_Color(colors[i],2)
        for(dir=1;dir>=-1;dir-=2)
            if((direction==1 && dir==-1)||(direction==2 && dir==1))
                continue
            endif
            suf=SelectString(dir==1,"C","H");pre=base+sel[i]+"_"+suf
            Wave x=$(b+SelectString(sm,"plotT","gridT"+suf)),y=$(b+SelectString(sm,SelectString(dir==1,"coolM","heatM"),"sg"+suf))
            WaveStats/Q y
            if(V_npnts<2)
                continue
            endif
            Duplicate/O x,$(pre+"_T");Duplicate/O y,$(pre+"_M")
            Wave sx=$(pre+"_T"),sy=$(pre+"_M")
            sx=x[p]+273.15*k;sy=y[p]/scale
            for(pt=0;pt<numpnts(sy);pt+=1)
                if(numtype(sy[pt])==0 && (numtype(xmin+xmax)!=0 || (sx[pt]>=xmin+273.15*k && sx[pt]<=xmax+273.15*k)))
                    lowY=min(lowY,sy[pt]);highY=max(highY,sy[pt])
                endif
            endfor
            if(count==0)
                Display/N=$win/W=(20,35,545,420) sy vs sx
            else
                AppendToGraph/W=$win sy vs sx
            endif
            tr=StringFromList(ItemsInList(TraceNameList(win,";",1))-1,TraceNameList(win,";",1))
            ModifyGraph/W=$win rgb($tr)=(r,g,blue),lSize($tr)=l,lStyle($tr)=SelectNumber(dir==1,2,0)
            leg+=SelectString(strlen(leg)>0,"","\r")+"\\s("+tr+") "+MT21_Legend(names[i])+SelectString(direction==3,"",SelectString(dir==1," Cooling"," Heating"))
            count+=1
            for(j=1;j<=2;j+=1)
                if((j==1&&!show1)||(j==2&&!show2))
                    continue
                endif
                Wave dx=$(b+"gridT"+suf),dy=$(b+SelectString(j==1,"d2","d1")+suf)
                WaveStats/Q dy
                ds=max(abs(V_min),abs(V_max))
                if(V_npnts<2 || numtype(ds)!=0 || ds<=0)
                    continue
                endif
                Duplicate/O dx,$(pre+"_DT");Duplicate/O dy,$(pre+"_D"+num2istr(j))
                Wave st=$(pre+"_DT"),sd=$(pre+"_D"+num2istr(j))
                st=dx[p]+273.15*k;sd=sc*dy[p]/ds
                if(separate)
                    if(dCount==0)
                        Display/N=$derivWin/W=(20,35,545,420) sd vs st
                    else
                        AppendToGraph/W=$derivWin sd vs st
                    endif
                    tr=StringFromList(ItemsInList(TraceNameList(derivWin,";",1))-1,TraceNameList(derivWin,";",1))
                    ModifyGraph/W=$derivWin rgb($tr)=(r,g,blue),lStyle($tr)=SelectNumber(j==1,3,2)
                    dLeg+=SelectString(dCount>0,"","\r")+"\\s("+tr+") "+MT21_Legend(names[i])+" "+SelectString(j==1,"d²M/dT²","dM/dT")
                    dCount+=1
                    continue
                endif
                AppendToGraph/W=$win/R sd vs st
                tr=StringFromList(ItemsInList(TraceNameList(win,";",1))-1,TraceNameList(win,";",1))
                ModifyGraph/W=$win rgb($tr)=(r,g,blue),lStyle($tr)=SelectNumber(j==1,3,2),lSize($tr)=0.8*l
                leg+="\r\\s("+tr+") "+MT21_Legend(names[i])+" "+SelectString(j==1,"d²M/dT²","dM/dT")
                count+=1
            endfor
        endfor
    endfor
    SVAR activeId=root:Packages:MTWB:current
    if(strlen(activeId))
        MT20_LoadSampleSettings(activeId)
    endif
    if(count==0)
        DoAlert 0,"作図する試料・測定方向・質量を確認してください。"
        return -1
    endif
    ModifyGraph/W=$win gFont="Times New Roman",gfRelSize=f,mirror(bottom)=1,standoff=0,tick=2,minor=0,axThick=1.5,width=0,height=0
    if(ratio<1)
        ModifyGraph/W=$win width={Aspect,ratio}
    else
        ModifyGraph/W=$win height={Aspect,1/ratio}
    endif
    Label/W=$win bottom SelectString(k,"Temperature (°C)","Temperature (K)")
    Label/W=$win left SelectString(u==0,SelectString(u==1,"Magnetization (arb. units)","Magnetization (emu/g)"),"Magnetic moment (emu)")
    if(!yt)
        ModifyGraph/W=$win tick(left)=3,noLabel(left)=1
    endif
    if(WhichListItem("right",AxisList(win))<0)
        ModifyGraph/W=$win mirror(left)=SelectNumber(yt,2,1)
    endif
    if(major>0)
        ModifyGraph/W=$win manTick(bottom)={0,major,0,0}
        if(mi>0)
            ModifyGraph/W=$win minor(bottom)=1,manMinor(bottom)={round(major/mi)-1,0},btLen(bottom)=15,stLen(bottom)=7.5
        endif
    endif
    if(numtype(xmin+xmax)==0)
        SetAxis/W=$win bottom xmin+273.15*k,xmax+273.15*k
    endif
    if(numtype(lowY+highY)==0)
        Variable span=max(highY-lowY,abs(highY)*0.001+1e-12)
        Variable bottomY=SelectNumber(numtype(ymin)==0,lowY-0.16*span,ymin)
        Variable topY=SelectNumber(numtype(ymax)==0,highY+0.05*span,ymax)
        if(topY>bottomY)
            SetAxis/W=$win left bottomY,topY
        endif
    endif
    if(WhichListItem("right",AxisList(win))>=0)
        SetAxis/W=$win right -1.25*sc,1.25*sc
        Label/W=$win right "Scaled derivatives (arb. units)"
    endif
    if(legendPos==1)
        Legend/W=$win/C/N=MTLegend/J/F=0/A=RT leg
    elseif(legendPos==2)
        Legend/W=$win/C/N=MTLegend/J/F=0/A=LT leg
    elseif(legendPos==3)
        Legend/W=$win/C/N=MTLegend/J/F=0/A=RB leg
    elseif(legendPos==4)
        Legend/W=$win/C/N=MTLegend/J/F=0/A=LB leg
    endif
    DoWindow/T $win,pname
    MT22_Font(win,0)
    MT20_PreviewRatio(win,ratio)
    if(dCount>0)
        ModifyGraph/W=$derivWin gFont="Times New Roman",gfRelSize=f,mirror=1,standoff=0,tick=2,width=0,height=0
        if(ratio<1)
            ModifyGraph/W=$derivWin width={Aspect,ratio}
        else
            ModifyGraph/W=$derivWin height={Aspect,1/ratio}
        endif
        Label/W=$derivWin bottom SelectString(k,"Temperature (°C)","Temperature (K)")
        Label/W=$derivWin left "Scaled derivatives (arb. units)"
        if(numtype(xmin+xmax)==0)
            SetAxis/W=$derivWin bottom xmin+273.15*k,xmax+273.15*k
        endif
        if(major>0)
            ModifyGraph/W=$derivWin manTick(bottom)={0,major,0,0}
        endif
        Legend/W=$derivWin/C/N=MTLegend/J/F=0/A=RT dLeg
        DoWindow/T $derivWin,pname+" - derivatives"
        MT22_Font(derivWin,0)
        MT20_PreviewRatio(derivWin,ratio)
        DoWindow/F $win
    endif
    if(ar)
        MT20_StudioArrows(win,base)
    endif
    SetWindow $win,hook(MT22Drag)=MT22_GraphHook
    return count
End

Function MT20_StudioArrows(win,base)
    String win,base
    Wave/T sel=root:Packages:MTWB:studioIds
    NVAR k=root:Packages:MTWB:studioK,adx=root:Packages:MTWB:arrowDX,ady=root:Packages:MTWB:arrowDY,direction=root:Packages:MTWB:studioDirection
    Variable i,j,p0,dist,best,x,y,dx,dy,lo,hi,spanY,ai,n,bot,top,tx,ty,tLabel,fs,align
    String b,pre,suf,key
    SetDrawLayer/W=$win/K ProgFront
    SetDrawLayer/W=$win ProgFront
    Make/O/D/N=(0,4) $(base+"annotationHit")
    Make/O/T/N=0 $(base+"annotationHitKeys")
    Wave hits=$(base+"annotationHit")
    Wave/T hitKeys=$(base+"annotationHitKeys")
    fs=MT22_ArrowSize(win,0)
    GetAxis/W=$win/Q bottom
    lo=V_min;hi=V_max;dx=(hi-lo)*adx
    GetAxis/W=$win/Q left
    bot=V_min;top=V_max;spanY=top-bot
    MT20_AnnotationInit(base)
    Wave/T keys=$(base+"annotationKeys")
    Wave offsetsX=$(base+"annotationDX"),offsetsY=$(base+"annotationDY")
    for(i=0;i<numpnts(sel);i+=1)
        b=MTWB_Path(sel[i])
        Wave ct=$(b+"candidateT"),cb=$(b+"candidateBranch")
        Wave/T ck=$(b+"candidateKind"),st=$(b+"candidateStatus")
        for(j=0;j<numpnts(ct);j+=1)
            if(cmpstr(st[j],"Accepted")!=0 || (direction==1 && cb[j]!=1) || (direction==2 && cb[j]!=-1))
                continue
            endif
            suf=SelectString(cb[j]==1,"C","H");pre=base+sel[i]+"_"+suf
            Wave/Z xx=$(pre+"_T"),yy=$(pre+"_M")
            if(!WaveExists(xx)||!WaveExists(yy))
                continue
            endif
            x=ct[j]+273.15*k
            if(x<lo||x>hi)
                continue
            endif
            best=-1;dist=Inf
            for(p0=0;p0<numpnts(xx);p0+=1)
                if(numtype(yy[p0])==0 && abs(xx[p0]-x)<dist)
                    best=p0;dist=abs(xx[p0]-x)
                endif
            endfor
            if(best<0 || dist>5)
                continue
            endif
            tLabel=x
            x=xx[best];y=yy[best]
            key=MT20_AnnotationKey(sel[i],cb[j],ct[j],ck[j])
            ai=MT20_AnnotationIndex(keys,key)
            dx=(hi-lo)*SelectNumber(x>lo+0.65*(hi-lo),0.10,-0.15);dy=spanY*SelectNumber(y>bot+0.7*spanY,0.13,-0.13)
            NVAR/Z manualDefault=root:Packages:MTWB:manualArrowDefault
            if(NVAR_Exists(manualDefault))
                if(manualDefault)
                    dx=(hi-lo)*adx;dy=spanY*ady
                endif
            endif
            if(ai>=0)
                dx=(hi-lo)*offsetsX[ai];dy=spanY*offsetsY[ai]
            endif
            tx=max(lo+0.025*(hi-lo),min(hi-0.025*(hi-lo),x+dx))
            ty=max(bot+0.045*spanY,min(top-0.045*spanY,y+dy))
            align=SelectNumber(tx>lo+0.68*(hi-lo),0,2)
            SetDrawEnv/W=$win xcoord=bottom,ycoord=left,linefgc=(0,0,0),arrow=1,arrowlen=7,linethick=1
            DrawLine/W=$win tx,ty,x,y
            SetDrawEnv/W=$win xcoord=bottom,ycoord=left,fname="Times New Roman",fsize=fs,textxjust=align,textyjust=1
            DrawText/W=$win tx,ty,MT22_ArrowLabel(ck[j],tLabel,k)
            n=numpnts(hitKeys);InsertPoints n,1,hitKeys,hits
            hitKeys[n]=key;hits[n][0]=x;hits[n][1]=y;hits[n][2]=tx;hits[n][3]=ty
        endfor
    endfor
    SetDrawLayer/W=$win UserFront
    return 0
End

Function MT20_ProjectSave()
    SVAR project=root:Packages:MTWB:projectID,pname=root:Packages:MTWB:studioName
    Wave/T sel=root:Packages:MTWB:studioIds,names=root:Packages:MTWB:studioLabels,projects=root:Packages:MTWB:projectNames
    Wave colors=root:Packages:MTWB:studioColors
    String base="root:Packages:MTWB:Projects:"+project+":"
    NewDataFolder/O $(RemoveEnding(base,":"))
    Duplicate/O sel,$(base+"ids");Duplicate/O names,$(base+"labels");Duplicate/O colors,$(base+"colors")
    String/G $(base+"name")=pname
    String keys="studioDirection;studioD1;studioD2;studioSeparate;studioSmooth;studioArrows;studioRatio;studioFont;studioLine;studioLegend;studioYTick;studioScale;studioUnit;studioNorm;studioK;studioXMin;studioXMax;studioYMin;studioYMax;studioXT;studioMinor;studioFontMode;studioFixedFont;studioArrowFont;"
    Make/O/D/N=(ItemsInList(keys)) $(base+"settings")
    Wave settings=$(base+"settings")
    Variable i,found=0
    for(i=0;i<numpnts(settings);i+=1)
        NVAR val=$("root:Packages:MTWB:"+StringFromList(i,keys))
        settings[i]=val
    endfor
    for(i=0;i<numpnts(projects);i+=1)
        if(cmpstr(projects[i],project)==0)
            found=1
        endif
    endfor
    if(!found)
        i=numpnts(projects);InsertPoints i,1,projects;projects[i]=project
    endif
    return 0
End

Function MT20_ProjectLoad()
    Wave/T projects=root:Packages:MTWB:projectNames
    SVAR project=root:Packages:MTWB:projectID,pname=root:Packages:MTWB:studioName
    if(!numpnts(projects))
        return -1
    endif
    String choices="",base
    Variable i,pick=1
    for(i=0;i<numpnts(projects);i+=1)
        base="root:Packages:MTWB:Projects:"+projects[i]+":"
        SVAR nm=$(base+"name")
        choices+=projects[i]+" "+nm+";"
    endfor
    Prompt pick,"作図プロジェクト",popup,choices
    DoPrompt "保存した作図を開く",pick
    if(V_flag)
        return -1
    endif
    project=projects[pick-1];base="root:Packages:MTWB:Projects:"+project+":"
    SVAR pickedName=$(base+"name")
    pname=pickedName
    Wave/T ids=$(base+"ids"),labels=$(base+"labels")
    Wave colors=$(base+"colors"),settings=$(base+"settings")
    Duplicate/O ids,root:Packages:MTWB:studioIds;Duplicate/O labels,root:Packages:MTWB:studioLabels;Duplicate/O colors,root:Packages:MTWB:studioColors
    String keys="studioDirection;studioD1;studioD2;studioSeparate;studioSmooth;studioArrows;studioRatio;studioFont;studioLine;studioLegend;studioYTick;studioScale;studioUnit;studioNorm;studioK;studioXMin;studioXMax;studioYMin;studioYMax;studioXT;studioMinor;studioFontMode;studioFixedFont;studioArrowFont;"
    for(i=0;i<numpnts(settings);i+=1)
        NVAR val=$("root:Packages:MTWB:"+StringFromList(i,keys))
        val=settings[i]
    endfor
    MT20_StudioRefresh()
    String win="MT20_Figure_"+project
    MT20_StudioDraw()
    return 0
End

Function MT20_StudioButton(ba) : ButtonControl
    STRUCT WMButtonAction &ba
    if(ba.eventCode!=2)
        return 0
    endif
    Wave/T ids=root:Packages:MTWB:ids,sel=root:Packages:MTWB:studioIds,names=root:Packages:MTWB:studioLabels
    Wave colors=root:Packages:MTWB:studioColors
    SVAR project=root:Packages:MTWB:projectID,pname=root:Packages:MTWB:studioName
    NVAR serial=root:Packages:MTWB:projectSerial
    Variable row,fmt=1,j,col,number,target=1
    String nm,win="MT20_Figure_"+project,tmp
    strswitch(ba.ctrlName)
        case "add":
            ControlInfo/W=MT20_StudioPanel available
            if(V_Value>=0 && V_Value<numpnts(ids))
                MT20_StudioAdd(ids[V_Value])
            endif
            break
        case "remove":
            ControlInfo/W=MT20_StudioPanel selected
            if(V_Value>=0 && V_Value<numpnts(sel))
                DeletePoints V_Value,1,sel,names,colors
            endif
            break
        case "curve":
            ControlInfo/W=MT20_StudioPanel selected
            row=V_Value
            if(row>=0 && row<numpnts(sel))
                nm=names[row];col=colors[row]+1;number=row+1
                Prompt nm,"凡例名"
                Prompt col,"線色",popup,"赤;青;緑;黒;橙;紫"
                Prompt number,"表示順（1から）"
                DoPrompt "曲線を編集",nm,col,number
                if(!V_flag && number>=1 && number<=numpnts(sel) && number==floor(number))
                    names[row]=nm;colors[row]=col-1
                    tmp=sel[row];nm=names[row];j=colors[row]
                    DeletePoints row,1,sel,names,colors
                    InsertPoints number-1,1,sel,names,colors
                    sel[number-1]=tmp;names[number-1]=nm;colors[number-1]=j
                endif
            endif
            break
        case "style":
            MT20_StudioStyle()
            break
        case "axes":
            MT20_StudioAxes()
            break
        case "units":
            MT20_StudioUnits()
            break
        case "kelvin":
            NVAR sk=root:Packages:MTWB:studioK
            sk=1-sk
            break
        case "fontSize":
            if(MT22_FontDialog(0)==0 && WinType(win)==1)
                MT22_Font(win,0)
                DoUpdate
                NVAR showAr=root:Packages:MTWB:studioArrows
                if(showAr)
                    MT20_StudioArrows(win,"root:Packages:MTWB:Projects:"+project+":")
                endif
                String dw="MT20_Derivative_"+project
                if(WinType(dw)==1)
                    MT22_Font(dw,0)
                endif
            endif
            return 0
        case "arrows":
            MT20_AnnotationDialog()
            break
        case "new":
            MT20_ProjectSave()
            nm="MT comparison"
            Prompt nm,"新しい作図名"
            DoPrompt "別の作図を作る",nm
            if(!V_flag && strlen(nm))
                serial+=1;project="P"+num2istr(serial);pname=nm
            endif
            break
        case "projectSave":
            nm=pname
            Prompt nm,"作図名"
            DoPrompt "作図設定を保存（PXP内）",nm
            if(!V_flag && strlen(nm))
                pname=nm;MT20_ProjectSave()
            endif
            return 0
        case "projectLoad":
            MT20_ProjectLoad()
            return 0
        case "export":
            if(WinType(win)!=1)
                return -1
            endif
            Prompt fmt,"出力形式",popup,"PDF;PNG (300dpi);SVG"
            Prompt target,"出力対象",popup,"磁化グラフ;別ウィンドウの微分グラフ"
            DoPrompt "学術用グラフ出力",fmt,target
            if(target==2)
                win="MT20_Derivative_"+project
            endif
            if(!V_flag && WinType(win)==1)
                NVAR outputRatio=root:Packages:MTWB:studioRatio
                ModifyGraph/W=$win width=(min(400,400*outputRatio)),height=(min(400,400/outputRatio))
                DoUpdate
                NVAR showArrow=root:Packages:MTWB:studioArrows
                if(target==1 && showArrow)
                    MT20_StudioArrows(win,"root:Packages:MTWB:Projects:"+project+":")
                endif
                if(fmt==1)
                    SavePICT/WIN=$win/E=-8
                elseif(fmt==2)
                    SavePICT/WIN=$win/E=-5/RES=300
                else
                    SavePICT/WIN=$win/E=-9
                endif
                ModifyGraph/W=$win width=0,height=0
            endif
            return 0
    endswitch
    MT20_StudioRefresh()
    MT20_StudioDraw()
    return 0
End

Function MT20_StudioCheck(ca) : CheckBoxControl
    STRUCT WMCheckboxAction &ca
    if(ca.eventCode==2)
        MT20_StudioDraw()
    endif
    return 0
End

Function MT20_DirectionPopup(pa) : PopupMenuControl
    STRUCT WMPopupAction &pa
    if(pa.eventCode==2)
        NVAR dir=root:Packages:MTWB:studioDirection
        dir=pa.popNum
        MT20_StudioDraw()
    endif
    return 0
End

Function MT20_Studio()
    MT20_StudioInit();MT20_StudioRefresh()
    NVAR dir=root:Packages:MTWB:studioDirection
    DoWindow/K MT20_StudioPanel
    NewPanel/N=MT20_StudioPanel/W=(770,34,1285,554) as "MT 作図スタジオ"
    TitleBox head,pos={12,9},title="3  グラフ作成 / 論文・スライド",frame=0,fSize=16
    TitleBox a1,pos={12,34},title="登録試料",frame=0
    TitleBox a2,pos={267,34},title="作図に使う試料",frame=0
    ListBox available,pos={12,55},size={235,126},listWave=root:Packages:MTWB:availableRows,titleWave=root:Packages:MTWB:availCols,mode=1,widths={35,145,100}
    ListBox selected,pos={267,55},size={236,126},listWave=root:Packages:MTWB:studioRows,titleWave=root:Packages:MTWB:studioCols,mode=1,widths={35,200}
    Button add,pos={12,188},size={120,25},title="→ 試料追加",proc=MT20_StudioButton
    Button remove,pos={137,188},size={120,25},title="選択から除外",proc=MT20_StudioButton
    Button curve,pos={267,188},size={236,25},title="凡例・色・順番を編集",proc=MT20_StudioButton
    PopupMenu direction,pos={12,225},size={170,22},title="方向",value="昇温;降温;両方",mode=dir,proc=MT20_DirectionPopup
    CheckBox smooth,pos={195,225},title="平滑化",variable=root:Packages:MTWB:studioSmooth,proc=MT20_StudioCheck
    CheckBox arrowsOn,pos={320,225},title="採用点表示",variable=root:Packages:MTWB:studioArrows,proc=MT20_StudioCheck
    CheckBox d1,pos={12,252},title="一次微分",variable=root:Packages:MTWB:studioD1,proc=MT20_StudioCheck
    CheckBox d2,pos={150,252},title="二次微分",variable=root:Packages:MTWB:studioD2,proc=MT20_StudioCheck
    CheckBox separate,pos={290,252},title="微分を別グラフ",variable=root:Packages:MTWB:studioSeparate,proc=MT20_StudioCheck
    TitleBox styleHead,pos={12,282},title="グラフ書式",frame=0,fSize=14
    Button style,pos={12,306},size={155,25},title="比率・文字・凡例",proc=MT20_StudioButton
    Button axes,pos={180,306},size={155,25},title="軸範囲・目盛り",proc=MT20_StudioButton
    Button units,pos={348,306},size={155,25},title="磁化単位・規格化",proc=MT20_StudioButton
    Button arrows,pos={12,338},size={155,25},title="矢印の位置（数値）",proc=MT20_StudioButton
    Button new,pos={180,338},size={155,25},title="新しい作図",proc=MT20_StudioButton
    Button projectLoad,pos={348,338},size={155,25},title="保存済み作図を開く",proc=MT20_StudioButton
    Button kelvin,pos={12,370},size={155,25},title="℃ / K 切替",proc=MT20_StudioButton
    Button fontSize,pos={180,370},size={155,25},title="文字サイズ設定",proc=MT20_StudioButton
    TitleBox dragHint,pos={12,400},title="矢印の文字をドラッグ：先端は固定",frame=0
    SetVariable pname,pos={12,425},size={491,20},title="作図名",value=root:Packages:MTWB:studioName
    Button projectSave,pos={12,458},size={235,28},title="作図設定を保存",proc=MT20_StudioButton
    Button export,pos={267,458},size={236,28},title="PDF / PNG / SVG 出力",proc=MT20_StudioButton
    MT20_StudioDraw()
    MT024_Attach("MT20_StudioPanel")
    return 0
End


Function MT20_AnalysisOverlay(id)
    String id
    String b=MTWB_Path(id),win="MT20_AnalysisPanel#MTGraph"
    Wave x=$(b+"plotT"),h=$(b+"heatM"),c=$(b+"coolM")
    KillWindow/Z $win
    WaveStats/Q h
    Variable hasH=V_npnts>1
    WaveStats/Q c
    Variable hasC=V_npnts>1
    if(!hasH && !hasC)
        return 0
    endif
    if(hasH)
        Display/HOST=MT20_AnalysisPanel/N=MTGraph/W=(12,100,550,475) h vs x
        ModifyGraph/W=$win rgb(heatM)=(55000,0,0)
        if(hasC)
            AppendToGraph/W=$win c vs x
            ModifyGraph/W=$win rgb(coolM)=(0,0,55000),lStyle(coolM)=2
        endif
    else
        Display/HOST=MT20_AnalysisPanel/N=MTGraph/W=(12,100,550,475) c vs x
        ModifyGraph/W=$win rgb(coolM)=(0,0,55000)
    endif
    ModifyGraph/W=$win gfRelSize=4,gFont="Times New Roman",mirror=1,tick=2,standoff=0,width=0,height=0
    NVAR k=root:Packages:MTWB:analysisK
    Label/W=$win bottom SelectString(k,"Temperature (°C)","Temperature (K)")
    MT024_Layout("MT20_AnalysisPanel")
    MT22_Font(win,1)
    Label/W=$win left "Magnetic moment (emu)"
    String leg=""
    if(hasH)
        leg="\\s(heatM) Heating"
    endif
    if(hasC)
        leg+=SelectString(hasH,"","\r")+"\\s(coolM) Cooling"
    endif
    Legend/W=$win/C/N=MTLegend/J/F=0/A=RT leg
    TitleBox branchTitle,win=MT20_AnalysisPanel,title="昇温・降温"
    MTWB_Arrows(win,id,1);MTWB_Arrows(win,id,-1)
    return 0
End


Function MT20_ImportDuplicate(t,m,h,stamp)
    Wave t,m,h
    Wave/T stamp
    MTWB_Init()
    Wave/T ids=root:Packages:MTWB:ids
    Variable i,j,match
    String b
    for(i=0;i<numpnts(ids);i+=1)
        b=MTWB_Path(ids[i])
        Wave oldT=$(b+"rawT"),oldM=$(b+"rawM"),oldH=$(b+"rawH")
        Wave/T oldS=$(b+"rawTime")
        if(numpnts(oldT)!=numpnts(t))
            continue
        endif
        match=1
        for(j=0;j<numpnts(t);j+=1)
            if(oldT[j]!=t[j] || oldM[j]!=m[j] || cmpstr(oldS[j],stamp[j])!=0)
                match=0
                break
            endif
            if(numtype(h[j])==0 && (numtype(oldH[j])!=0 || oldH[j]!=h[j]))
                match=0
                break
            endif
        endfor
        if(match)
            return 1
        endif
    endfor
    return 0
End

Function MT20_RemoveEmptyFolder()
    MT20_Init()
    SVAR path=root:Packages:MTWB:folderPath
    Wave/T folders=root:Packages:MTWB:folders,groups=root:Packages:MTWB:groups
    if(!strlen(path))
        return -1
    endif
    Variable i,row=MT20_FolderIndex(path)
    if(row<0)
        return -1
    endif
    for(i=0;i<numpnts(groups);i+=1)
        if(MT20_Within(groups[i],path))
            DoAlert 0,"試料を移動してから空フォルダを削除してください。"
            return -1
        endif
    endfor
    for(i=0;i<numpnts(folders);i+=1)
        if(i!=row && MT20_Within(folders[i],path))
            DoAlert 0,"子フォルダが存在します。"
            return -1
        endif
    endfor
    DoAlert 1,"空フォルダを削除しますか？ 測定データは削除されません。"
    if(V_flag!=1)
        return -1
    endif
    DeletePoints row,1,folders
    path=MT20_Parent(path)
    MT20_Refresh()
    return 0
End

Function MT20_BackupCandidates(id)
    String id
    String b=MTWB_Path(id)
    Duplicate/O $(b+"candidateT"),$(b+"undoT")
    Duplicate/O $(b+"candidateBranch"),$(b+"undoBranch")
    Duplicate/O $(b+"candidateScore"),$(b+"undoScore")
    Duplicate/O $(b+"candidateKind"),$(b+"undoKind")
    Duplicate/O $(b+"candidateMethod"),$(b+"undoMethod")
    Duplicate/O $(b+"candidateStatus"),$(b+"undoStatus")
    return 0
End

Function MT20_UndoCandidates(id)
    String id
    String b=MTWB_Path(id)
    Wave/Z backup=$(b+"undoT")
    if(!WaveExists(backup))
        return -1
    endif
    Duplicate/FREE $(b+"candidateT"),tempT
    Duplicate/FREE $(b+"candidateBranch"),tempBranch
    Duplicate/FREE $(b+"candidateScore"),tempScore
    Duplicate/FREE $(b+"candidateKind"),tempKind
    Duplicate/FREE $(b+"candidateMethod"),tempMethod
    Duplicate/FREE $(b+"candidateStatus"),tempStatus
    Duplicate/O $(b+"undoT"),$(b+"candidateT")
    Duplicate/O $(b+"undoBranch"),$(b+"candidateBranch")
    Duplicate/O $(b+"undoScore"),$(b+"candidateScore")
    Duplicate/O $(b+"undoKind"),$(b+"candidateKind")
    Duplicate/O $(b+"undoMethod"),$(b+"candidateMethod")
    Duplicate/O $(b+"undoStatus"),$(b+"candidateStatus")
    Duplicate/O tempT,$(b+"undoT")
    Duplicate/O tempBranch,$(b+"undoBranch")
    Duplicate/O tempScore,$(b+"undoScore")
    Duplicate/O tempKind,$(b+"undoKind")
    Duplicate/O tempMethod,$(b+"undoMethod")
    Duplicate/O tempStatus,$(b+"undoStatus")
    return 0
End

Function/S MT20_SettingKeys()
    return "sgPercent;step;reversal;minT;maxT;depth;distance;sgOrder;smoothMethod;"
End

Function MT20_SaveSampleSettings(id)
    String id
    String b=MTWB_Path(id),keys=MT20_SettingKeys()
    Make/O/D/N=(ItemsInList(keys)) $(b+"analysisSettings")
    Wave settings=$(b+"analysisSettings")
    Variable i
    for(i=0;i<numpnts(settings);i+=1)
        NVAR value=$("root:Packages:MTWB:"+StringFromList(i,keys))
        settings[i]=value
    endfor
    return 0
End

Function MT20_LoadSampleSettings(id)
    String id
    String b=MTWB_Path(id),keys=MT20_SettingKeys()
    Wave/Z settings=$(b+"analysisSettings")
    if(!WaveExists(settings))
        MT20_SaveSampleSettings(id)
        return 0
    endif
    Variable i
    for(i=0;i<numpnts(settings);i+=1)
        NVAR value=$("root:Packages:MTWB:"+StringFromList(i,keys))
        value=settings[i]
    endfor
    return 0
End

Function MT20_TransitionPlot()
    MT20_Init()
    Wave/T ids=root:Packages:MTWB:ids,labels=root:Packages:MTWB:labels
    NewDataFolder/O root:Packages:MTWB:TransitionComparison
    Make/O/D/N=0 root:Packages:MTWB:TransitionComparison:xTc,root:Packages:MTWB:TransitionComparison:Tc,root:Packages:MTWB:TransitionComparison:xTn,root:Packages:MTWB:TransitionComparison:Tn
    Wave xTc=root:Packages:MTWB:TransitionComparison:xTc,Tc=root:Packages:MTWB:TransitionComparison:Tc,xTn=root:Packages:MTWB:TransitionComparison:xTn,Tn=root:Packages:MTWB:TransitionComparison:Tn
    Variable i,j,xv,r
    String b
    for(i=0;i<numpnts(ids);i+=1)
        b=MTWB_Path(ids[i])
        NVAR/Z composition=$(b+"compositionX")
        if(!NVAR_Exists(composition))
            continue
        endif
        xv=composition
        if(numtype(xv)!=0)
            continue
        endif
        Wave ct=$(b+"candidateT")
        Wave/T ck=$(b+"candidateKind"),st=$(b+"candidateStatus")
        for(j=0;j<numpnts(ct);j+=1)
            if(cmpstr(st[j],"Accepted")!=0)
                continue
            endif
            if(cmpstr(ck[j],"Tc")==0)
                r=numpnts(Tc);InsertPoints r,1,Tc,xTc;Tc[r]=ct[j];xTc[r]=xv
            elseif(cmpstr(ck[j],"Tn")==0)
                r=numpnts(Tn);InsertPoints r,1,Tn,xTn;Tn[r]=ct[j];xTn[r]=xv
            endif
        endfor
    endfor
    if(!numpnts(Tc) && !numpnts(Tn))
        DoAlert 0,"組成 x と採用済み転移点を登録してください。"
        return -1
    endif
    DoWindow/K MT20_TransitionGraph
    if(numpnts(Tc))
        Display/N=MT20_TransitionGraph Tc vs xTc
        if(numpnts(Tn))
            AppendToGraph Tn vs xTn
        endif
    else
        Display/N=MT20_TransitionGraph Tn vs xTn
    endif
    ModifyGraph mode=3,marker=19,gFont="Times New Roman",gfRelSize=4,mirror=1,tick=2
    Label bottom "Composition x"
    Label left "Transition temperature (°C)"
    Legend/C/F=0/A=RT
    return 0
End


Function MT20_Composition(id)
    String id
    String b=MTWB_Path(id)
    NVAR/Z old=$(b+"compositionX")
    Variable x=NaN
    if(NVAR_Exists(old))
        x=old
    endif
    Prompt x,"組成 x（未入力はNaN）"
    DoPrompt "組成情報",x
    if(!V_flag)
        Variable/G $(b+"compositionX")=x
    endif
    return 0
End

Function/S MT20_Repath(value,oldPath,newPath)
    String value,oldPath,newPath
    if(cmpstr(value,oldPath)==0)
        return newPath
    endif
    return newPath+value[strlen(oldPath),Inf]
End


Function MT20_PreviewRatio(win,ratio)
    String win
    Variable ratio
    ModifyGraph/W=$win width=0,height=0
    Variable i,wl,wt,ww,wh,pw,ph
    for(i=0;i<3;i+=1)
        DoUpdate
        GetWindow $win wsize
        wl=V_left;wt=V_top;ww=V_right-wl;wh=V_bottom-wt
        GetWindow $win psize
        pw=V_right-V_left;ph=V_bottom-V_top
        if(ratio<1)
            ww=max(140,ww-pw+ph*ratio)
        else
            wh=max(140,wh-ph+pw/ratio)
        endif
        MoveWindow/W=$win wl,wt,wl+ww,wt+wh
    endfor
    return 0
End


Function MT20_ToggleFolder(path)
    String path
    Wave/T collapsed=root:Packages:MTWB:collapsedFolders
    Variable i
    for(i=0;i<numpnts(collapsed);i+=1)
        if(cmpstr(collapsed[i],path)==0)
            DeletePoints i,1,collapsed
            return 0
        endif
    endfor
    i=numpnts(collapsed);InsertPoints i,1,collapsed;collapsed[i]=path
    return 1
End


Function/S MT20_AnnotationKey(id,branch,temp,kind)
    String id,kind
    Variable branch,temp
    return id+"|"+num2istr(branch)+"|"+num2str(temp)+"|"+kind
End

Function MT20_AnnotationInit(base)
    String base
    Wave/T/Z existing=$(base+"annotationKeys")
    if(!WaveExists(existing))
        Make/O/T/N=0 $(base+"annotationKeys")
        Make/O/D/N=0 $(base+"annotationDX"),$(base+"annotationDY")
    endif
    return 0
End

Function MT20_AnnotationIndex(keys,key)
    Wave/T keys
    String key
    Variable i
    for(i=0;i<numpnts(keys);i+=1)
        if(cmpstr(keys[i],key)==0)
            return i
        endif
    endfor
    return -1
End

Function MT20_AnnotationSet(base,key,dx,dy)
    String base,key
    Variable dx,dy
    MT20_AnnotationInit(base)
    Wave/T keys=$(base+"annotationKeys")
    Wave xx=$(base+"annotationDX"),yy=$(base+"annotationDY")
    Variable i=MT20_AnnotationIndex(keys,key)
    if(i<0)
        i=numpnts(keys);InsertPoints i,1,keys,xx,yy;keys[i]=key
    endif
    xx[i]=dx;yy[i]=dy
    return 0
End

Function MT20_AnnotationDialog()
    SVAR project=root:Packages:MTWB:projectID
    Wave/T sel=root:Packages:MTWB:studioIds,names=root:Packages:MTWB:studioLabels
    NVAR adx=root:Packages:MTWB:arrowDX,ady=root:Packages:MTWB:arrowDY
    String base="root:Packages:MTWB:Projects:"+project+":",b,choices="全体の既定値;",key
    NewDataFolder/O $(RemoveEnding(base,":"))
    MT20_AnnotationInit(base)
    Make/FREE/T/N=0 options
    Variable i,j,n,pick=1,dx=adx,dy=ady
    for(i=0;i<numpnts(sel);i+=1)
        b=MTWB_Path(sel[i])
        Wave ct=$(b+"candidateT"),cb=$(b+"candidateBranch")
        Wave/T ck=$(b+"candidateKind"),st=$(b+"candidateStatus")
        for(j=0;j<numpnts(ct);j+=1)
            if(cmpstr(st[j],"Accepted")!=0)
                continue
            endif
            n=numpnts(options);InsertPoints n,1,options
            options[n]=MT20_AnnotationKey(sel[i],cb[j],ct[j],ck[j])
            choices+=sel[i]+" "+ck[j]+" "+num2str(ct[j])+" C "+SelectString(cb[j]==1,"降温","昇温")+";"
        endfor
    endfor
    Prompt pick,"調整する矢印",popup,choices
    DoPrompt "転移点の表示位置",pick
    if(V_flag)
        return -1
    endif
    if(pick>1)
        key=options[pick-2]
        Wave/T keys=$(base+"annotationKeys")
        Wave xx=$(base+"annotationDX"),yy=$(base+"annotationDY")
        j=MT20_AnnotationIndex(keys,key)
        if(j>=0)
            dx=xx[j];dy=yy[j]
        endif
    endif
    Prompt dx,"横方向（グラフ幅の割合）"
    Prompt dy,"縦方向（グラフ高さの割合）"
    DoPrompt "矢印位置を調整",dx,dy
    if(V_flag || numtype(dx+dy)!=0 || abs(dx)>1 || abs(dy)>1)
        return -1
    endif
    if(pick==1)
        adx=dx;ady=dy
        Variable/G root:Packages:MTWB:manualArrowDefault=1
    else
        MT20_AnnotationSet(base,key,dx,dy)
    endif
    return 0
End

Function MT21_Init()
    NVAR/Z ready=root:Packages:MTWB:mt21Ready
    if(NVAR_Exists(ready))
        return 0
    endif
    Variable/G root:Packages:MTWB:mt21Ready=1
    Variable/G root:Packages:MTWB:analysisDir=1
    Variable/G root:Packages:MTWB:selectedCandidate=-1
    Wave/T ids=root:Packages:MTWB:ids
    Variable i
    for(i=0;i<numpnts(ids);i+=1)
        MT21_Name(ids[i],0)
        MT21_BranchData(ids[i])
    endfor
    return 0
End

Function/S MT21_Label(id)
    String id
    Wave/T ids=root:Packages:MTWB:ids,labels=root:Packages:MTWB:labels
    Variable i
    for(i=0;i<numpnts(ids);i+=1)
        if(cmpstr(ids[i],id)==0)
            return labels[i]
        endif
    endfor
    return id
End

Function/S MT21_Legend(value)
    String value
    value=ReplaceString("x = ",value,"x=")
    value=ReplaceString("x =",value,"x=")
    value=ReplaceString("x= ",value,"x=")
    value=ReplaceString("x=",value,"x = ")
    value=ReplaceString("x = -",value,"x = −")
    value=ReplaceString("℃",value,"°C")
    String prefixText="",heatText="",ambientText=""
    // Compact label with one decimal and an explicit four-digit firing temperature.
    SplitString/E="^(.*x = [−+]?[0-9]+[.][0-9])([0-9]{4})[ ]*°C[ ]*,?[ ]*(in[A-Za-z0-9]+.*)$" value,prefixText,heatText,ambientText
    if(V_flag==3)
        return prefixText+" "+heatText+" °C, "+ambientText
    endif
    SplitString/E="^(.* )([0-9]{3,4})[ ]*(?:°C|C)?[ ]*,?[ ]*(in[A-Za-z0-9]+.*)$" value,prefixText,heatText,ambientText
    if(V_flag==3)
        return prefixText+heatText+" °C, "+ambientText
    endif
    return value
End

Function MT21_Name(id,ask)
    String id
    Variable ask
    String b=MTWB_Path(id),serialText="",material="",comp="",firing="",atmos="",suffix="",src="",header="",oldLabel=MT21_Label(id),tmp=""
    SVAR/Z source=$(b+"sourceName"),head=$(b+"headerName")
    if(SVAR_Exists(source))
        src=source
    endif
    if(SVAR_Exists(head))
        header=head
    endif
    String both=src+" "+header+" "+oldLabel
    SplitString/E="(?i)MT[-_ ]([0-9]{3,})" both,serialText
    if(!strlen(serialText))
        SplitString/E="^([0-9]{3,})" oldLabel,serialText
    endif
    SplitString/E="(?i)(CuFeQS)" both,material
    if(!strlen(material))
        SplitString/E="(?i)(?:MT[-_ ]*)?[0-9]{3,}[-_ ]+([A-Za-z][A-Za-z0-9+.]*)" both,material
        if(GrepString(material,"(?i)^(x|in|air|N2|V|repeat|copy)$"))
            material=""
        endif
    endif
    SplitString/E="(?i)x[ ]*=[ ]*([-+]?[0-9]+[.]?[0-9]*)" both,comp
    SplitString/E="(?i)([0-9]{3,4})[ ]*C?[-_ ]*in" both,firing
    if(GrepString(both,"(?i)in[-_ ]*air|[ ]air"))
        atmos="inAir"
    elseif(GrepString(both,"(?i)in[-_ ]*N2|[ ]N2"))
        atmos="inN2"
    elseif(GrepString(both,"(?i)in[-_ ]*V|vacuum"))
        atmos="inV"
    endif
    if(!strlen(material) && ask==0 && GrepString(id,"^S[1-6]$") && (cmpstr(serialText,"015")==0 || cmpstr(serialText,"016")==0 || cmpstr(serialText,"054")==0))
        // Existing QS project records; do not infer this for other IDs.
        material="CuFeQS"
    endif
    Wave/T allIds=root:Packages:MTWB:ids
    Variable j
    for(j=0;j<numpnts(allIds);j+=1)
        if(cmpstr(id,allIds[j])==0)
            continue
        endif
        String other=MTWB_Path(allIds[j])
        SVAR/Z os=$(other+"nameSerial"),om=$(other+"nameMaterial"),oc=$(other+"nameComp")
        if(SVAR_Exists(os) && strlen(serialText))
            if(cmpstr(os,serialText)==0)
                if(!strlen(material))
                    material=om
                endif
                if(!strlen(comp))
                    comp=oc
                endif
            endif
        endif
    endfor
    if(GrepString(both,"(?i)repeat|MT-016-2-"))
        suffix=" (再測定)"
    elseif(strsearch(both,"コピー",0)>=0 || GrepString(both,"(?i)copy|heating.only"))
        suffix=" (昇温コピー)"
    endif
    SVAR/Z sn=$(b+"nameSerial"),nm=$(b+"nameMaterial"),cx=$(b+"nameComp"),ft=$(b+"nameFiring"),at=$(b+"nameAtmos"),sf=$(b+"nameSuffix")
    if(SVAR_Exists(sn))
        serialText=sn
        material=SelectString(strlen(nm)>0,material,nm)
        comp=SelectString(strlen(cx)>0,comp,cx)
        firing=SelectString(strlen(ft)>0,firing,ft)
        atmos=SelectString(strlen(at)>0,atmos,at)
        suffix=SelectString(strlen(sf)>0,suffix,sf)
    endif
    if(ask)
        Prompt serialText,"通し番号（XRD・試料台帳と同じ）"
        Prompt material,"材料名"
        Prompt comp,"組成 x の値（例 -0.1）"
        Prompt firing,"焼成温度 ℃"
        Prompt atmos,"焼成雰囲気（inAir / inN2 / inV）"
        Prompt suffix,"測定の区別（任意）"
        DoPrompt "登録名を確認・修正",serialText,material,comp,firing,atmos,suffix
        if(V_flag)
            return -1
        endif
    endif
    String/G $(b+"nameSerial")=serialText,$(b+"nameMaterial")=material,$(b+"nameComp")=comp,$(b+"nameFiring")=firing,$(b+"nameAtmos")=atmos,$(b+"nameSuffix")=suffix
    String labelText=SelectString(strlen(serialText)>0,"番号未確認",serialText)+" "+SelectString(strlen(material)>0,"材料未確認",material)+" "+SelectString(strlen(comp)>0,"組成未確認","x="+comp)+" "+SelectString(strlen(firing)>0,"温度未確認",firing)+" "+SelectString(strlen(atmos)>0,"雰囲気未確認",atmos)+suffix
    Wave/T ids=root:Packages:MTWB:ids,labels=root:Packages:MTWB:labels
    Variable i
    for(i=0;i<numpnts(ids);i+=1)
        if(cmpstr(ids[i],id)==0)
            labels[i]=labelText
        endif
    endfor
    Variable/G $(b+"compositionX")=str2num(comp)
    return 0
End

Function MT21_BranchData(id)
    String id
    String b=MTWB_Path(id),dest
    Wave/Z t=$(b+"rawT"),m=$(b+"rawM"),h=$(b+"rawH"),br=$(b+"branch"),cy=$(b+"cycle")
    Wave/T/Z stamp=$(b+"rawTime")
    if(!WaveExists(br) || !WaveExists(t))
        return 0
    endif
    Variable dir,i,n,j
    for(dir=1;dir>=-1;dir-=2)
        dest=b+SelectString(dir==1,"Cooling:","Heating:")
        NewDataFolder/O $(RemoveEnding(dest,":"))
        n=0
        for(i=0;i<numpnts(br);i+=1)
            n+=br[i]==dir
        endfor
        Make/O/D/N=(n) $(dest+"rawT"),$(dest+"rawM"),$(dest+"rawH"),$(dest+"cycle")
        Make/O/T/N=(n) $(dest+"rawTime")
        Wave dt=$(dest+"rawT"),dm=$(dest+"rawM"),dh=$(dest+"rawH"),dc=$(dest+"cycle")
        Wave/T ds=$(dest+"rawTime")
        j=0
        for(i=0;i<numpnts(br);i+=1)
            if(br[i]==dir)
                dt[j]=t[i];dm[j]=m[i];dh[j]=h[i];dc[j]=cy[i];ds[j]=stamp[i]
                j+=1
            endif
        endfor
    endfor
    return 0
End

Function MT21_SelectedArrow(win,id,dir)
    String win,id
    Variable dir
    NVAR row=root:Packages:MTWB:selectedCandidate
    String b=MTWB_Path(id)
    Wave ct=$(b+"candidateT"),cb=$(b+"candidateBranch"),pt=$(b+"plotT"),pm=$(b+"plotM"),br=$(b+"branch")
    Wave/T ck=$(b+"candidateKind")
    if(row<0 || row>=numpnts(ct))
        return 0
    endif
    if(cb[row]!=dir)
        return 0
    endif
    NVAR k=root:Packages:MTWB:analysisK
    Variable j,best=-1,d=Inf,x=ct[row]+273.15*k,y,dx,dy
    for(j=0;j<numpnts(pt);j+=1)
        if(br[j]==dir && abs(pt[j]-x)<d)
            best=j;d=abs(pt[j]-x)
        endif
    endfor
    if(best<0 || d>5)
        return 0
    endif
    y=pm[best]
    WaveStats/Q pt
    Variable tmin=min(273.15*k,100*floor((V_min-273.15*k)/100)+273.15*k),tmax=max(600+273.15*k,100*ceil((V_max-273.15*k)/100)+273.15*k)
    dx=(tmax-tmin)*SelectNumber(x>tmin+0.7*(tmax-tmin),0.12,-0.22)
    Wave yy=$(b+SelectString(dir==1,"coolM","heatM"))
    WaveStats/Q yy
    dy=max(V_max-V_min,abs(V_max)*0.001+1e-12)*SelectNumber(y>V_min+0.7*(V_max-V_min),0.15,-0.15)
    SetDrawEnv/W=$win xcoord=bottom,ycoord=left,linefgc=(60000,30000,0),arrow=1,arrowlen=9
    DrawLine/W=$win x+dx,y+dy,x,y
    SetDrawEnv/W=$win xcoord=bottom,ycoord=left,fsize=MT22_ArrowSize(win,1),fname="Times New Roman"
    DrawText/W=$win x+dx,y+dy,MT22_ArrowLabel(ck[row],x,k)
    return 0
End

Function MT22_Init()
    NVAR/Z ready=root:Packages:MTWB:mt22Ready
    if(NVAR_Exists(ready))
        return 0
    endif
    Variable/G root:Packages:MTWB:mt22Ready=1
    Variable/G root:Packages:MTWB:studioFontMode=1
    Variable/G root:Packages:MTWB:studioFixedFont=18
    Variable/G root:Packages:MTWB:studioArrowFont=13
    Variable/G root:Packages:MTWB:analysisK=0
    Variable/G root:Packages:MTWB:analysisFontMode=1
    Variable/G root:Packages:MTWB:analysisFixedFont=13
    Variable/G root:Packages:MTWB:analysisRelativeFont=4
    Variable/G root:Packages:MTWB:analysisArrowFont=12
    String/G root:Packages:MTWB:dragKey=""
    Variable/G root:Packages:MTWB:dragDX=0,root:Packages:MTWB:dragDY=0
    return 0
End

Function/S MT22_ArrowLabel(kind,t,k)
    String kind
    Variable t,k
    String text=kind
    if(cmpstr(kind,"Tn")==0)
        text="\\f02T\\f00\\BN\\M"
    elseif(cmpstr(kind,"Tc")==0)
        text="\\f02T\\f00\\BC\\M"
    endif
    String value
    if(k)
        sprintf value,"%.0f K",round(t)
    else
        sprintf value,"%.6g °C",t
    endif
    return text+" = "+value
End

Function MT22_Font(win,analysis)
    String win
    Variable analysis
    String prefix=SelectString(analysis,"studio","analysis")
    NVAR mode=$("root:Packages:MTWB:"+prefix+"FontMode"),fixed=$("root:Packages:MTWB:"+prefix+"FixedFont")
    NVAR rel=$("root:Packages:MTWB:"+SelectString(analysis,"studioFont","analysisRelativeFont"))
    if(mode==1)
        ModifyGraph/W=$win gfRelSize=0,gfSize=fixed
    else
        ModifyGraph/W=$win gfSize=0,gfRelSize=rel
    endif
    return 0
End

Function MT22_ArrowSize(win,analysis)
    String win
    Variable analysis
    String prefix=SelectString(analysis,"studio","analysis")
    NVAR mode=$("root:Packages:MTWB:"+prefix+"FontMode"),af=$("root:Packages:MTWB:"+prefix+"ArrowFont")
    if(mode==1)
        return af
    endif
    GetWindow $win psize
    return max(7,min(50,af*min(V_right-V_left,V_bottom-V_top)/300))
End

Function MT22_FontDialog(analysis)
    Variable analysis
    String prefix=SelectString(analysis,"studio","analysis")
    NVAR mode=$("root:Packages:MTWB:"+prefix+"FontMode"),fixed=$("root:Packages:MTWB:"+prefix+"FixedFont"),af=$("root:Packages:MTWB:"+prefix+"ArrowFont")
    NVAR rel=$("root:Packages:MTWB:"+SelectString(analysis,"studioFont","analysisRelativeFont"))
    Variable m=mode,f=fixed,a=af,r=rel
    Prompt m,"文字の拡縮",popup,"固定サイズ;ウィンドウに比例"
    Prompt f,"軸・凡例の文字サイズ (pt)"
    Prompt a,"転移点ラベルの文字サイズ (pt)"
    Prompt r,"自動拡縮率 (%)"
    DoPrompt "文字サイズ設定",m,f,a,r
    if(V_flag || f<6 || f>72 || a<6 || a>72 || r<1 || r>15)
        return -1
    endif
    mode=m;fixed=f;af=a;rel=r
    return 0
End

Function MT22_GraphHook(h)
    STRUCT WMWinHookStruct &h
    String win=h.winName
    SVAR/Z project=root:Packages:MTWB:projectID,key=root:Packages:MTWB:dragKey
    NVAR/Z ar=root:Packages:MTWB:studioArrows,ox=root:Packages:MTWB:dragDX,oy=root:Packages:MTWB:dragDY
    if(!SVAR_Exists(project) || !SVAR_Exists(key) || !NVAR_Exists(ar))
        return 0
    endif
    if(cmpstr(win,"MT20_Figure_"+project)!=0 || !ar)
        return 0
    endif
    String base="root:Packages:MTWB:Projects:"+project+":"
    Wave/Z hit=$(base+"annotationHit")
    Wave/T/Z keys=$(base+"annotationHitKeys")
    if(!WaveExists(hit) || !WaveExists(keys))
        return 0
    endif
    Variable px=h.mouseLoc.h,py=h.mouseLoc.v,i,j=-1,d,best=Inf,tx,ty,lo,hi,bot,top
    if(h.eventCode==3)
        key=""
        if(h.eventMod & 16)
            return 0
        endif
        for(i=0;i<numpnts(keys);i+=1)
            tx=PixelFromAxisVal(win,"bottom",hit[i][2]);ty=PixelFromAxisVal(win,"left",hit[i][3])
            d=abs(py-ty)+0.2*abs(px-tx)
            if(abs(py-ty)<=24 && abs(px-tx)<=160 && d<best)
                best=d;j=i
            endif
        endfor
        if(j<0)
            return 0
        endif
        key=keys[j]
        ox=AxisValFromPixel(win,"bottom",px)-hit[j][2]
        oy=AxisValFromPixel(win,"left",py)-hit[j][3]
        return 1
    elseif(h.eventCode==4 || h.eventCode==5)
        if(!strlen(key))
            return 0
        endif
        for(i=0;i<numpnts(keys);i+=1)
            if(cmpstr(keys[i],key)==0)
                j=i
                break
            endif
        endfor
        if(j<0)
            key=""
            return 0
        endif
        GetAxis/W=$win/Q bottom
        lo=V_min;hi=V_max
        GetAxis/W=$win/Q left
        bot=V_min;top=V_max
        tx=AxisValFromPixel(win,"bottom",px)-ox
        ty=AxisValFromPixel(win,"left",py)-oy
        tx=max(lo+0.025*(hi-lo),min(hi-0.025*(hi-lo),tx))
        ty=max(bot+0.045*(top-bot),min(top-0.045*(top-bot),ty))
        MT20_AnnotationSet(base,key,(tx-hit[j][0])/(hi-lo),(ty-hit[j][1])/(top-bot))
        MT20_StudioArrows(win,base)
        if(h.eventCode==5 || !(h.eventMod & 1))
            key=""
        endif
        return 1
    elseif(h.eventCode==6)
        key=""
        MT20_StudioArrows(win,base)
    elseif(h.eventCode==1 || h.eventCode==2)
        key=""
    endif
    return 0
End

// MT024 responsive panels for Igor Pro 9 on Windows
Function/S MT024_Names()
    return "MTWorkbench;MT20_Manager;MT20_AnalysisPanel;MT20_StudioPanel"
End

Function MT024_FitAll()
    String names=MT024_Names(),win
    Variable i
    for(i=0;i<ItemsInList(names);i+=1)
        win=StringFromList(i,names)
        if(WinType(win)==7)
            MT024_Attach(win)
        endif
    endfor
    return 0
End

Function/S MT024_Frame(win)
    String win
    GetWindow kwFrameInner wsize
    return num2str(V_right-V_left)+";"+num2str(V_bottom-V_top)+";"+num2str(PanelResolution(win)/ScreenResolution)
End

Function MT024_Watch(s)
    STRUCT WMBackgroundStruct &s
    String names=MT024_Names(),win
    Variable i,found=0
    for(i=0;i<ItemsInList(names);i+=1)
        win=StringFromList(i,names)
        if(WinType(win)==7)
            found=1
            if(cmpstr(GetUserData(win,"","MT024Frame"),MT024_Frame(win))!=0)
                Execute/P/Q "MT024_FitAll()"
                return 0
            endif
        endif
    endfor
    return !found
End

Function MT024_Hook(s)
    STRUCT WMWinHookStruct &s
    if(s.eventCode==6 && WhichListItem(s.winName,MT024_Names())>=0)
        MT024_Layout(s.winName)
    endif
    return 0
End

Function MT024_Attach(win)
    String win
    if(WinType(win)!=7 || cmpstr(IgorInfo(2),"Windows")!=0)
        return 0
    endif
    String stamp=MT024_Frame(win)
    Variable fw=str2num(StringFromList(0,stamp)),fh=str2num(StringFromList(1,stamp))
    Variable bw,bh
    MT024_Bounds(win,bw,bh)
    if(fw<120 || fh<100 || bw<=0)
        return 0
    endif
    Variable ratio=min((fw-16)/bw,(fh-42)/bh)
    Variable ww=bw*ratio,hh=bh*ratio
    Variable xx=4+(fw-16-ww)/2,yy=4+(fh-42-hh)/2
    ModifyPanel/W=$win fixedSize=0
    SetWindow $win userdata(MT024Frame)=stamp,userdata(MT024Busy)="1"
    SetWindow $win hook(MT024Size)=MT024_Hook
    GetWindow $win maximize
    if(!V_Value)
        MoveWindow/W=$win xx,yy,xx+ww,yy+hh
    endif
    SetWindow $win userdata(MT024Busy)="0"
    MT024_Layout(win)
    CtrlNamedBackground MT024Watch,status
    if(NumberByKey("RUN",S_info)!=1)
        CtrlNamedBackground MT024Watch,proc=MT024_Watch,period=30,dialogsOK=0,burst=0
        CtrlNamedBackground MT024Watch,start
    endif
    return 0
End

Function MT024_Bounds(win,bw,bh)
    String win
    Variable &bw
    Variable &bh
    bw=0
    bh=0
    strswitch(win)
        case "MTWorkbench":
            bw=490
            bh=470
            break
        case "MT20_Manager":
            bw=740
            bh=370
            break
        case "MT20_AnalysisPanel":
            bw=1066
            bh=510
            break
        case "MT20_StudioPanel":
            bw=515
            bh=520
            break
    endswitch
    return 0
End

Function MT024_Layout(win)
    String win
    if(WinType(win)!=7 || cmpstr(GetUserData(win,"","MT024Busy"),"1")==0)
        return 0
    endif
    Variable bw,bh
    MT024_Bounds(win,bw,bh)
    if(bw<=0)
        return 0
    endif
    SetWindow $win userdata(MT024Busy)="1"
    Variable factor=PanelResolution(win)/ScreenResolution
    GetWindow $win maximize
    Variable isMax=V_Value
    GetWindow $win wsizeRM
    Variable vw=(V_right-V_left)/factor,vh=(V_bottom-V_top)/factor
    GetWindow $win doScroll
    if(!isMax && min(vw/bw,vh/bh)<0.60)
        SetWindow $win doScroll=(max(vw,bw*0.60)*factor,max(vh,bh*0.60)*factor)
    elseif(V_Value)
        SetWindow $win doScroll=0
    endif
    GetWindow $win wsizeForControls
    Variable ww=V_right,hh=V_bottom
    Variable z=max(0.60,min(ww/bw,hh/bh)),ox=max(0,(ww-bw*z)/2),oy=max(0,(hh-bh*z)/2)
    strswitch(win)
        case "MTWorkbench":
            ModifyControl h1,win=$win,pos={ox+12*z,oy+9*z},fSize=max(7,round(15*z))
            ModifyControl samples,win=$win,pos={ox+12*z,oy+33*z},size={466*z,116*z},fSize=max(7,round(11*z))
            ListBox samples,win=$win,widths={42*z,36*z,105*z,283*z}
            ModifyControl active,win=$win,pos={ox+12*z,oy+154*z},size={175*z,18*z},fSize=max(7,round(11*z))
            ModifyControl groupView,win=$win,pos={ox+195*z,oy+154*z},size={283*z,18*z},fSize=max(7,round(11*z))
            ModifyControl h257,win=$win,pos={ox+12*z,oy+257*z},fSize=max(7,round(15*z))
            ModifyControl h327,win=$win,pos={ox+12*z,oy+327*z},fSize=max(7,round(15*z))
            ModifyControl h397,win=$win,pos={ox+12*z,oy+397*z},fSize=max(7,round(15*z))
            ModifyControl import,win=$win,pos={ox+12*z,oy+178*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl waves,win=$win,pos={ox+170*z,oy+178*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl metadata,win=$win,pos={ox+328*z,oy+178*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl toggle,win=$win,pos={ox+12*z,oy+205*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl all,win=$win,pos={ox+170*z,oy+205*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl clear,win=$win,pos={ox+328*z,oy+205*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl filter,win=$win,pos={ox+12*z,oy+232*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl rename,win=$win,pos={ox+170*z,oy+232*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl switchPlot,win=$win,pos={ox+328*z,oy+232*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl plots,win=$win,pos={ox+12*z,oy+275*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl overlay,win=$win,pos={ox+170*z,oy+275*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl diag,win=$win,pos={ox+328*z,oy+275*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl ratio,win=$win,pos={ox+12*z,oy+302*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl style,win=$win,pos={ox+170*z,oy+302*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl settings,win=$win,pos={ox+328*z,oy+302*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl detect,win=$win,pos={ox+12*z,oy+345*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl manual,win=$win,pos={ox+170*z,oy+345*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl editOne,win=$win,pos={ox+328*z,oy+345*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl edit,win=$win,pos={ox+12*z,oy+372*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl summary,win=$win,pos={ox+170*z,oy+372*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl tangent,win=$win,pos={ox+328*z,oy+372*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl export,win=$win,pos={ox+12*z,oy+415*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl batch,win=$win,pos={ox+170*z,oy+415*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl csv,win=$win,pos={ox+328*z,oy+415*z},size={150*z,23*z},fSize=max(7,round(11*z))
            ModifyControl hint,win=$win,pos={ox+12*z,oy+444*z},fSize=max(7,round(10*z))
            break
        case "MT20_Manager":
            ModifyControl head,win=$win,pos={ox+12*z,oy+8*z},fSize=max(7,round(16*z))
            ModifyControl folderList,win=$win,pos={ox+12*z,oy+34*z},size={220*z,222*z},fSize=max(7,round(11*z))
            ModifyControl sampleList,win=$win,pos={ox+242*z,oy+34*z},size={486*z,222*z},fSize=max(7,round(11*z))
            ListBox sampleList,win=$win,widths={45*z,350*z,90*z}
            ModifyControl pathView,win=$win,pos={ox+12*z,oy+263*z},size={716*z,20*z},fSize=max(7,round(11*z))
            ModifyControl folderNew,win=$win,pos={ox+12*z,oy+292*z},size={105*z,25*z},fSize=max(7,round(11*z))
            ModifyControl folderRename,win=$win,pos={ox+122*z,oy+292*z},size={105*z,25*z},fSize=max(7,round(11*z))
            ModifyControl folderMove,win=$win,pos={ox+232*z,oy+292*z},size={105*z,25*z},fSize=max(7,round(11*z))
            ModifyControl folderUp,win=$win,pos={ox+342*z,oy+292*z},size={105*z,25*z},fSize=max(7,round(11*z))
            ModifyControl sampleMove,win=$win,pos={ox+452*z,oy+292*z},size={105*z,25*z},fSize=max(7,round(11*z))
            ModifyControl find,win=$win,pos={ox+562*z,oy+292*z},size={166*z,25*z},fSize=max(7,round(11*z))
            ModifyControl add,win=$win,pos={ox+12*z,oy+327*z},size={175*z,25*z},fSize=max(7,round(11*z))
            ModifyControl info,win=$win,pos={ox+192*z,oy+327*z},size={175*z,25*z},fSize=max(7,round(11*z))
            ModifyControl analyze,win=$win,pos={ox+372*z,oy+327*z},size={175*z,25*z},fSize=max(7,round(11*z))
            ModifyControl studio,win=$win,pos={ox+552*z,oy+327*z},size={176*z,25*z},fSize=max(7,round(11*z))
            break
        case "MT20_AnalysisPanel":
            ModifyControl head,win=$win,pos={ox+12*z,oy+9*z},fSize=max(7,round(16*z))
            ModifyControl heat,win=$win,pos={ox+562*z,oy+35*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl cool,win=$win,pos={ox+730*z,oy+35*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl overlay,win=$win,pos={ox+898*z,oy+35*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl sg,win=$win,pos={ox+562*z,oy+70*z},fSize=max(7,round(11*z))
            ModifyControl first,win=$win,pos={ox+685*z,oy+70*z},fSize=max(7,round(11*z))
            ModifyControl second,win=$win,pos={ox+802*z,oy+70*z},fSize=max(7,round(11*z))
            ModifyControl proposed,win=$win,pos={ox+920*z,oy+70*z},fSize=max(7,round(11*z))
            ModifyControl candidates,win=$win,pos={ox+562*z,oy+96*z},size={491*z,195*z},fSize=max(7,round(11*z))
            ListBox candidates,win=$win,widths={65*z,48*z,50*z,80*z,248*z}
            ModifyControl conditions,win=$win,pos={ox+562*z,oy+305*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl detect,win=$win,pos={ox+730*z,oy+305*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl edit,win=$win,pos={ox+898*z,oy+305*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl manual,win=$win,pos={ox+562*z,oy+340*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl tangent,win=$win,pos={ox+730*z,oy+340*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl studio,win=$win,pos={ox+898*z,oy+340*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl undo,win=$win,pos={ox+562*z,oy+375*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl kelvin,win=$win,pos={ox+730*z,oy+375*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl fontSize,win=$win,pos={ox+898*z,oy+375*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl branchTitle,win=$win,pos={ox+12*z,oy+72*z},fSize=max(7,round(14*z))
            if(WinType("MT20_AnalysisPanel#MTGraph"))
                MoveSubwindow/W=MT20_AnalysisPanel#MTGraph fnum=(ox+12*z,oy+100*z,ox+550*z,oy+475*z)
            endif
            break
        case "MT20_StudioPanel":
            ModifyControl head,win=$win,pos={ox+12*z,oy+9*z},fSize=max(7,round(16*z))
            ModifyControl a1,win=$win,pos={ox+12*z,oy+34*z},fSize=max(7,round(11*z))
            ModifyControl a2,win=$win,pos={ox+267*z,oy+34*z},fSize=max(7,round(11*z))
            ModifyControl available,win=$win,pos={ox+12*z,oy+55*z},size={235*z,126*z},fSize=max(7,round(11*z))
            ListBox available,win=$win,widths={35*z,145*z,100*z}
            ModifyControl selected,win=$win,pos={ox+267*z,oy+55*z},size={236*z,126*z},fSize=max(7,round(11*z))
            ListBox selected,win=$win,widths={35*z,200*z}
            ModifyControl add,win=$win,pos={ox+12*z,oy+188*z},size={120*z,25*z},fSize=max(7,round(11*z))
            ModifyControl remove,win=$win,pos={ox+137*z,oy+188*z},size={120*z,25*z},fSize=max(7,round(11*z))
            ModifyControl curve,win=$win,pos={ox+267*z,oy+188*z},size={236*z,25*z},fSize=max(7,round(11*z))
            ModifyControl direction,win=$win,pos={ox+12*z,oy+225*z},size={170*z,22*z},fSize=max(7,round(11*z))
            ModifyControl smooth,win=$win,pos={ox+195*z,oy+225*z},fSize=max(7,round(11*z))
            ModifyControl arrowsOn,win=$win,pos={ox+320*z,oy+225*z},fSize=max(7,round(11*z))
            ModifyControl d1,win=$win,pos={ox+12*z,oy+252*z},fSize=max(7,round(11*z))
            ModifyControl d2,win=$win,pos={ox+150*z,oy+252*z},fSize=max(7,round(11*z))
            ModifyControl separate,win=$win,pos={ox+290*z,oy+252*z},fSize=max(7,round(11*z))
            ModifyControl styleHead,win=$win,pos={ox+12*z,oy+282*z},fSize=max(7,round(14*z))
            ModifyControl style,win=$win,pos={ox+12*z,oy+306*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl axes,win=$win,pos={ox+180*z,oy+306*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl units,win=$win,pos={ox+348*z,oy+306*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl arrows,win=$win,pos={ox+12*z,oy+338*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl new,win=$win,pos={ox+180*z,oy+338*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl projectLoad,win=$win,pos={ox+348*z,oy+338*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl kelvin,win=$win,pos={ox+12*z,oy+370*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl fontSize,win=$win,pos={ox+180*z,oy+370*z},size={155*z,25*z},fSize=max(7,round(11*z))
            ModifyControl dragHint,win=$win,pos={ox+12*z,oy+400*z},fSize=max(7,round(11*z))
            ModifyControl pname,win=$win,pos={ox+12*z,oy+425*z},size={491*z,20*z},fSize=max(7,round(11*z))
            ModifyControl projectSave,win=$win,pos={ox+12*z,oy+458*z},size={235*z,28*z},fSize=max(7,round(11*z))
            ModifyControl export,win=$win,pos={ox+267*z,oy+458*z},size={236*z,28*z},fSize=max(7,round(11*z))
            break
    endswitch
    SetWindow $win userdata(MT024Busy)="0"
    return 0
End

