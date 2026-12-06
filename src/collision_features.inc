// Included inside GameBackend::State. No native-code patching: use the game's
// verified per-unit IgnoredColliders list, also checked by the KMG base filter.
struct IgnoredEntry { Root collider; bool added=false; unsigned mask=0; };
Root collisionUnit,collisionList,guardGame,guardControl,guardOverlapBuffer;
guard::Decision guardDecision;
bool guardScanLimited=false;
double guardDeathObservedUntil=0;
std::vector<IgnoredEntry> ignoredEntries;
Field guardFlag=nullptr;bool guardOriginal=false,guardWritten=false;
bool phaseAppliedNow=false,guardAppliedNow=false;
double nextCollisionScan=0;
unsigned lastCollisionWanted=0;
Root lastGuardScanGame;
std::map<Obj,unsigned> collisionDesired;
std::vector<Root> collisionDesiredRoots;
static constexpr unsigned PhaseMask=1,GuardMask=2;

std::vector<Obj> featureFindAll(Klass type,std::size_t limit){
    if(!type||!a.class_get_type||!a.type_get_object)throw std::runtime_error("Thiếu metadata tìm đối tượng");
    Obj t=a.type_get_object(a.class_get_type(type));if(!t)throw std::runtime_error("Thiếu System.Type");
    int sort=0;void*args[]={t,&sort};Root arr(a,invoke(method(unity("Object"),"FindObjectsByType",2),nullptr,args));
    if(!arr.get())return {};
    std::size_t n=a.array_length(arr.get()),head=a.array_object_header_size();
    if(n>limit||head<16||head>128)throw std::runtime_error("Danh sách đối tượng vượt giới hạn");
    std::vector<Obj> out;out.reserve(n);
    for(std::size_t i=0;i<n;++i){Obj o=nullptr;if(safeReadAt(arr.get(),head+i*sizeof(Obj),o)&&isValidObjectPointer(o))out.push_back(o);}
    return out;
}
Obj featureCapsule(Obj control){
    Obj unit=readObjFieldNamed(control,{"kunit"});if(!unit||!inheritsFrom(a.object_get_class(unit),"KinematicControllerUnit")||!alive(unit))return nullptr;
    Obj motor=readObjFieldNamed(unit,{"Motor"});
    if(!motor||!inheritsFrom(a.object_get_class(motor),"KinematicCharacterMotor")||!alive(motor))return nullptr;
    if(readObjFieldNamed(motor,{"CharacterController"})!=unit)return nullptr;
    Obj col=readObjFieldNamed(motor,{"Capsule"});return col&&alive(col)&&inheritsFrom(a.object_get_class(col),"Collider")?col:nullptr;
}
Obj featureIgnoredList(Obj unit){
    if(!unit)return nullptr;Field f=tryField(a.object_get_class(unit),"IgnoredColliders");
    if(!f)return nullptr;int type=a.type_get_type(a.field_get_type(f));
    if(type!=0x12&&type!=0x15&&type!=0x1c)return nullptr;
    Obj list=read<Obj>(unit,f);return isValidObjectPointer(list)?list:nullptr;
}
bool featureListContains(Obj list,Obj collider){void*args[]={collider};return unbox<bool>(call(list,"Contains",1,args));}
void featureListAdd(Obj list,Obj collider){void*args[]={collider};call(list,"Add",1,args);if(!featureListContains(list,collider))throw std::runtime_error("Chưa xác nhận bỏ va chạm");}
void featureListRemove(Obj list,Obj collider){void*args[]={collider};call(list,"Remove",1,args);if(featureListContains(list,collider))throw std::runtime_error("Chưa khôi phục va chạm");}
bool restoreGuardFlag(){
    Obj g=guardGame.get();bool restored=true;
    try{if(g&&guardWritten&&alive(g)&&readObjFieldNamed(g,{"_myActor"})==guardControl.get()&&read<bool>(g,guardFlag,2))restored=writeField(g,guardFlag,guardOriginal);}catch(...){restored=false;}
    if(restored){guardGame.reset();guardControl.reset();guardFlag=nullptr;guardWritten=false;}
    return restored;
}
bool restoreCollisions(){
    phaseAppliedNow=guardAppliedNow=false;
    bool ok=restoreGuardFlag();Obj u=collisionUnit.get(),list=collisionList.get();
    bool owner=false;try{owner=u&&alive(u)&&featureIgnoredList(u)==list;}catch(...){return false;}
    for(auto i=ignoredEntries.begin();i!=ignoredEntries.end();){
        try{if(owner&&i->added&&i->collider.get()&&featureListContains(list,i->collider.get()))featureListRemove(list,i->collider.get());i=ignoredEntries.erase(i);}catch(...){ok=false;++i;}
    }
    if(ignoredEntries.empty()){collisionUnit.reset();collisionList.reset();collisionDesired.clear();collisionDesiredRoots.clear();nextCollisionScan=0;lastCollisionWanted=0;lastGuardScanGame.reset();guardOverlapBuffer.reset();guardScanLimited=false;}
    return ok;
}
bool guardLifeActive(Obj c,Obj u,Obj g){
    guard::Life life;
    life.unitOwnerMatches=inheritsFrom(a.object_get_class(c),"ActorKMGPlayer")&&inheritsFrom(a.object_get_class(u),"KinematicControllerKMG")&&readObjFieldNamed(u,{"actorKMGPlayer"})==c;
    if(!life.unitOwnerMatches){guardDecision={};guardDecision.reason="Bảo vệ hiện chỉ hỗ trợ mini KMG";return false;}
    life.roundOwnerMatches=readObjFieldNamed(g,{"PlayerActorControl"})==c;
    life.fieldsReady=readFieldNamed(c,{"_terminate"},life.terminated)&&
        readFieldNamed(c,{"isDie"},life.die)&&readFieldNamed(c,{"<IsDeathInGame>k__BackingField"},life.death)&&
        readFieldNamed(c,{"<IsUserWatchMode>k__BackingField"},life.watch)&&readFieldNamed(c,{"<IsGoalIn>k__BackingField"},life.goal)&&
        readFieldNamed(c,{"<IsCanMove>k__BackingField"},life.canMove)&&readFieldNamed(c,{"<IsCanJump>k__BackingField"},life.canJump)&&
        readFieldNamed(c,{"<CurrentCharacterState>k__BackingField"},life.state)&&readFieldNamed(c,{"<MaxHp>k__BackingField"},life.maxHp)&&
        readFieldNamed(c,{"<CurrentHp>k__BackingField"},life.currentHp)&&readFieldNamed(g,{"isCurrentSuccess"},life.success)&&
        readFieldNamed(g,{"_targetResultStep"},life.resultStep)&&readFieldNamed(g,{"currentBattleState"},life.battle);
    guardDecision=guard::decide(life);return guardDecision.active;
}
std::vector<Obj> nearbyGuardColliders(Obj local){
    constexpr std::size_t capacity=1024;
    if(!guardOverlapBuffer.get()){
        Obj array=a.array_new(unity("Collider"),capacity);
        if(!array)throw std::runtime_error("Không tạo được bộ đệm vùng nguy hiểm");
        guardOverlapBuffer.set(a,array);
    }
    Vec3 center=worldPos(getTransform(local));float radius=48.f;int layerMask=-1,triggerMode=2;
    void*args[]={&center,&radius,guardOverlapBuffer.get(),&layerMask,&triggerMode};
    const int count=unbox<int>(invoke(method(unity("Physics"),"OverlapSphereNonAlloc",5),nullptr,args));
    if(count<0||count>int(capacity)||a.array_length(guardOverlapBuffer.get())!=capacity)throw std::runtime_error("Dữ liệu vùng nguy hiểm không hợp lệ");
    guardScanLimited=count==int(capacity);
    const std::size_t header=a.array_object_header_size();if(header<16||header>128)throw std::runtime_error("Sai header bộ đệm collider");
    std::vector<Obj> out;out.reserve(std::size_t(count));
    for(int i=0;i<count;++i){Obj col=nullptr;if(safeReadAt(guardOverlapBuffer.get(),header+std::size_t(i)*sizeof(Obj),col)&&isValidObjectPointer(col))out.push_back(col);}
    return out;
}
void collisionFeaturesTick(Obj local,Obj control,Model&m,double now,std::string&note){
    unsigned wanted=(m.enabled[Phase]?PhaseMask:0)|(m.enabled[MiniGuard]?GuardMask:0);
    if(!wanted||!m.license.valid){m.miniGuardStatus.clear();if(!restoreCollisions())throw std::runtime_error("Chờ khôi phục va chạm");return;}
    Obj unit=control?readObjFieldNamed(control,{"kunit"}):nullptr;
    if(!unit||!inheritsFrom(a.object_get_class(unit),"KinematicControllerUnit")||!alive(unit)){restoreCollisions();m.miniGuardStatus="Chờ nhân vật / hồi sinh";note="Va chạm: chờ nhân vật";return;}
    Obj list=featureIgnoredList(unit);
    if(!list)throw std::runtime_error("IgnoredColliders chưa sẵn sàng");
    if(collisionUnit.get()!=unit||collisionList.get()!=list){
        if(!restoreCollisions())throw std::runtime_error("Chờ khôi phục controller cũ");
        collisionUnit.set(a,unit);collisionList.set(a,list);nextCollisionScan=0;
    }
    Obj gameObj=nullptr;bool guardActive=false;
    if(wanted&GuardMask){
        guardDecision={};miniGameRoot.reset();gameObj=findMiniGame(local);guardActive=gameObj&&alive(gameObj)&&guardLifeActive(control,unit,gameObj);
        if(gameObj&&alive(gameObj)){currentMapId=getMiniGameId(gameObj);currentMapName=classLabel(gameObj);}
        if(guardAppliedNow&&guardDecision.lifeEnded)guardDeathObservedUntil=now+8.;
    }
    if(!guardActive){wanted&=~GuardMask;if(!restoreGuardFlag())throw std::runtime_error("Chờ khôi phục trạng thái mini");}
    if(wanted&GuardMask){
        if(classLabel(gameObj)=="MiniGameKMGGreenRedLight"&&readObjFieldNamed(gameObj,{"_myActor"})==control){
            if(guardGame.get()!=gameObj||guardControl.get()!=control){if(!restoreGuardFlag())throw std::runtime_error("Chờ đổi vòng đèn đỏ");guardGame.set(a,gameObj);guardControl.set(a,control);guardFlag=tryField(a.object_get_class(gameObj),"_isSendAttack");}
            if(!guardFlag||a.type_get_type(a.field_get_type(guardFlag))!=2)throw std::runtime_error("Sai kiểu trạng thái đèn đỏ");
            bool current=read<bool>(gameObj,guardFlag,2);
            if(!guardWritten)guardOriginal=current;
            if(!current){guardWritten=true;if(!writeField(gameObj,guardFlag,true)||!read<bool>(gameObj,guardFlag,2))throw std::runtime_error("Không xác nhận được trạng thái mini");}
        }else if(!restoreGuardFlag())throw std::runtime_error("Chờ khôi phục vòng đèn đỏ");
    }
    if(lastCollisionWanted!=wanted||lastGuardScanGame.get()!=gameObj){nextCollisionScan=0;lastCollisionWanted=wanted;lastGuardScanGame.set(a,gameObj);}
    // Remove a disabled feature immediately; keep entries shared with another feature.
    for(auto i=ignoredEntries.begin();i!=ignoredEntries.end();){
        i->mask&=wanted;
        if(!i->mask){if(i->added&&featureListContains(list,i->collider.get()))featureListRemove(list,i->collider.get());i=ignoredEntries.erase(i);}else ++i;
    }
    if(now>=nextCollisionScan){
        nextCollisionScan=now+.5;collisionDesired.clear();collisionDesiredRoots.clear();
        Obj ownBody=featureCapsule(control);
        Obj ownTransform=getTransform(local);
        auto add=[&](Obj col,unsigned mask){
            if(!col||col==ownBody||!alive(col)||!inheritsFrom(a.object_get_class(col),"Collider"))return;
            Obj tr=getTransform(col);for(int depth=0;tr&&depth<32;++depth){if(tr==ownTransform)return;tr=getParent(tr);}
            collisionDesired[col]|=mask;collisionDesiredRoots.emplace_back(a,col);
        };
        if(wanted&PhaseMask){
            std::int64_t ownUID=0;readFieldNamed(local,{"<SUID>k__BackingField"},ownUID);
            if(ownUID<=0)throw std::runtime_error("Chưa xác nhận UID local");
            for(Obj other:featureFindAll(game("ActorCharacter"),512)){try{
                if(other==local||!alive(other)||!inheritsFrom(a.object_get_class(other),"ActorCharacter"))continue;
                std::int64_t uid=0;if(!readFieldNamed(other,{"<SUID>k__BackingField"},uid)||uid<=0||uid==ownUID)continue;
                Obj remote=readObjFieldNamed(other,{"actorControl"});if(!remote||readObjFieldNamed(remote,{"actorBase"})!=other)continue;
                add(featureCapsule(remote),PhaseMask);
                for(Obj col:getComponentsInChildrenByName(componentGO(other),"Collider"))add(col,PhaseMask);
            }catch(...){continue;}}
        }
        if(wanted&GuardMask){
            Obj deadBox=readObjFieldNamed(unit,{"deadBoxTag"}),deadLine=readObjFieldNamed(unit,{"deadLineTag"}),finish=readObjFieldNamed(unit,{"finishLineTag"});
            if(!deadBox||!deadLine||!finish)throw std::runtime_error("Thiếu tag vật gây chết");
            auto match=[&](Obj col,Obj tag){void*args[]={tag};return unbox<bool>(call(col,"CompareTag",1,args));};
            for(Obj col:nearbyGuardColliders(local)){
                if(!alive(col)||col==ownBody)continue;
                // The finish tag always wins if a map has overlapping tag identities.
                if(!match(col,finish)&&(match(col,deadBox)||match(col,deadLine)))add(col,GuardMask);
            }
        }
        if(collisionDesired.size()>1024)throw std::runtime_error("Quá nhiều collider cần xử lý");
        for(auto i=ignoredEntries.begin();i!=ignoredEntries.end();){
            auto goal=collisionDesired.find(i->collider.get());
            if(goal==collisionDesired.end()){if(i->added&&featureListContains(list,i->collider.get()))featureListRemove(list,i->collider.get());i=ignoredEntries.erase(i);}else{i->mask=goal->second;++i;}
        }
    }
    for(auto[col,mask]:collisionDesired){
        mask&=wanted;if(!mask||!alive(col))continue;
        auto i=std::find_if(ignoredEntries.begin(),ignoredEntries.end(),[&](const auto&e){return e.collider.get()==col;});
        if(i==ignoredEntries.end()){IgnoredEntry e;e.collider.set(a,col);e.mask=mask;ignoredEntries.push_back(std::move(e));i=std::prev(ignoredEntries.end());}
        if(!featureListContains(list,col)){i->added=true;featureListAdd(list,col);}
    }
    phaseAppliedNow=std::any_of(ignoredEntries.begin(),ignoredEntries.end(),[](const auto&e){return (e.mask&PhaseMask)!=0;});
    guardAppliedNow=guardActive&&!guardScanLimited&&(guardWritten||std::any_of(ignoredEntries.begin(),ignoredEntries.end(),[](const auto&e){return (e.mask&GuardMask)!=0;}));
    if(m.enabled[Phase])note+="Xuyên người: "+std::to_string(std::count_if(ignoredEntries.begin(),ignoredEntries.end(),[](const auto&e){return (e.mask&PhaseMask)!=0;}))+" collider";
    if(m.enabled[MiniGuard]){
        m.miniGuardStatus=guardDecision.reason;
        if(guardActive&&guardScanLimited)m.miniGuardStatus="Vùng quá đông; bảo vệ chưa đầy đủ";
        else if(guardActive&&!guardAppliedNow)m.miniGuardStatus="Chưa có dữ liệu áp dụng ở gần nhân vật";
        if(now<guardDeathObservedUntil)m.miniGuardStatus+=" • Đã ghi nhận chết khi đang bật";
        if(!note.empty())note+=" • ";note+="Bất tử mini: "+m.miniGuardStatus;
    }else m.miniGuardStatus.clear();
}
