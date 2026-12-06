#include "game_backend.hpp"
#include "fake_il2cpp.hpp"
#include <algorithm>
#include <cassert>
#include <cstddef>
#include <unordered_map>
#include <memory>
using namespace fake;
struct SceneArray{void*klass=nullptr;void*monitor=nullptr;void*bounds=nullptr;std::size_t size=0;void*items[1024]{};};
SceneArray actorsArray,collidersArray;
Class*actorsType=nullptr;
std::unordered_map<void*,std::vector<void*>> lists;
std::unordered_map<void*,void*> tags;
bool failRemove=false;
int colliderGlobalQueries=0,overlapQueries=0;
std::vector<std::unique_ptr<SceneArray>> allocatedArrays;
void*featureArrayNew(void*,std::size_t n){auto p=std::make_unique<SceneArray>();assert(n<=1024);p->size=n;auto raw=p.get();allocatedArrays.push_back(std::move(p));return raw;}
const void*getType(void*c){return c;}void*getTypeObject(const void*t){return const_cast<void*>(t);}
std::size_t arrLength(void*p){return static_cast<SceneArray*>(p)->size;}
void*featureInvoke(const void*m,void*object,void**args,void**ex){
 *ex=nullptr;auto name=static_cast<const Method*>(m)->name;bool out=false;
 if(name=="FindObjectsByType"){if(args[0]!=actorsType)++colliderGlobalQueries;return args[0]==actorsType?&actorsArray:&collidersArray;}
 if(name=="OverlapSphereNonAlloc"){
  ++overlapQueries;assert(*static_cast<float*>(args[1])==48.f&&*static_cast<int*>(args[3])==-1&&*static_cast<int*>(args[4])==2);
  auto*out=static_cast<SceneArray*>(args[2]);for(std::size_t i=0;i<std::min(out->size,collidersArray.size);++i)out->items[i]=collidersArray.items[i];
  int count=int(collidersArray.size);std::memcpy(boolean.boxed.data(),&count,sizeof(count));return &boolean;
 }
 if(name=="Contains"){auto&v=lists[object];out=std::find(v.begin(),v.end(),args[0])!=v.end();}
 else if(name=="Add"){lists[object].push_back(args[0]);return nullptr;}
 else if(name=="Remove"){
  if(failRemove){failRemove=false;*ex=&boolean;return nullptr;}
  auto&v=lists[object];auto i=std::find(v.begin(),v.end(),args[0]);out=i!=v.end();if(out)v.erase(i);
 }
 else if(name=="CompareTag")out=tags[object]==args[0];
 else return runtime_invoke(m,object,args,ex);
 std::memcpy(boolean.boxed.data(),&out,sizeof(out));return &boolean;
}
void*featureResolve(const char*n){
 if(std::strcmp(n,"il2cpp_array_new")==0)return reinterpret_cast<void*>(&featureArrayNew);
 if(std::strcmp(n,"il2cpp_class_get_type")==0)return reinterpret_cast<void*>(&getType);
 if(std::strcmp(n,"il2cpp_type_get_object")==0)return reinterpret_cast<void*>(&getTypeObject);
 if(std::strcmp(n,"il2cpp_array_length")==0)return reinterpret_cast<void*>(&arrLength);
 if(std::strcmp(n,"il2cpp_runtime_invoke")==0)return reinterpret_cast<void*>(&featureInvoke);
 return resolve(n);
}
int main(){
 using namespace vt;using namespace vt::ios;
 auto&component=cls("Component","UnityEngine");auto&mono=cls("MonoBehaviour","UnityEngine");mono.parent=&component;
 auto&actorClass=cls("ActorCharacter");actorClass.parent=&mono;actorsType=&actorClass;
 auto&controlBase=cls("ActorControl");auto&miniControl=cls("ActorMiniGameControl");miniControl.parent=&controlBase;
 auto&kmg=cls("ActorKMGPlayer");kmg.parent=&miniControl;
 auto&unitBase=cls("KinematicControllerUnit","PlayTogether.Kinematic");unitBase.parent=&mono;
 auto&unitClass=cls("KinematicControllerKMG");unitClass.parent=&unitBase;
 auto&motorClass=cls("KinematicCharacterMotor","KinematicCharacterController");motorClass.parent=&mono;
 auto&colliderClass=cls("Collider","UnityEngine");colliderClass.parent=&component;
 auto&capsuleClass=cls("CapsuleCollider","UnityEngine");capsuleClass.parent=&colliderClass;
 auto&gameBase=cls("MiniGameUnit","PlayTogether.MiniGame");gameBase.parent=&mono;
 auto&gameUnit=cls("MiniGameKMGUnit","PlayTogether.MiniGame");gameUnit.parent=&gameBase;
 auto&gameClass=cls("MiniGameKMGGreenRedLight","PlayTogether.MiniGame");gameClass.parent=&gameUnit;
 auto&actorControlF=field(actorClass,"actorControl",0x12,8);auto&uidF=field(actorClass,"<SUID>k__BackingField",0x0a,8);
 auto&ownerF=field(controlBase,"actorBase",0x12,8);auto&termF=field(controlBase,"_terminate",2,1);auto&unitF=field(controlBase,"kunit",0x12,8);
 auto&motorF=field(unitBase,"Motor",0x12,8);auto&listF=field(unitBase,"IgnoredColliders",0x15,8);auto&backF=field(unitClass,"actorKMGPlayer",0x12,8);
 auto&motorBack=field(motorClass,"CharacterController",0x12,8);auto&capF=field(motorClass,"Capsule",0x12,8);
 auto&dieF=field(kmg,"isDie",2,1);auto&watchF=field(miniControl,"<IsUserWatchMode>k__BackingField",2,1);auto&goalF=field(miniControl,"<IsGoalIn>k__BackingField",2,1);auto&lifeF=field(kmg,"<CurrentCharacterState>k__BackingField",6,2);
 auto&deathF=field(miniControl,"<IsDeathInGame>k__BackingField",2,1);auto&moveF=field(miniControl,"<IsCanMove>k__BackingField",2,1);auto&jumpF=field(miniControl,"<IsCanJump>k__BackingField",2,1);
 auto&hpF=field(miniControl,"<CurrentHp>k__BackingField",0x08,4);auto&maxHpF=field(miniControl,"<MaxHp>k__BackingField",0x08,4);auto&playerF=field(gameUnit,"PlayerActorControl",0x12,8);
 auto&successF=field(gameUnit,"isCurrentSuccess",2,1);auto&resultF=field(gameUnit,"_targetResultStep",0x08,4);auto&battleF=field(gameBase,"currentBattleState",4,1);auto&tableF=field(gameUnit,"<KMGTableID>k__BackingField",0x09,4);
 auto&myF=field(gameClass,"_myActor",0x12,8);auto&redF=field(gameClass,"_isSendAttack",2,1);auto&selfF=field(gameUnit,"Self",0x12,8);
 auto&deadTagF=field(unitClass,"deadBoxTag",0x12,8);auto&lineTagF=field(unitClass,"deadLineTag",0x12,8);auto&finishTagF=field(unitClass,"finishLineTag",0x12,8);
 field(cls("ActorSystem"),"Self",0x12,8);
 Object sys{&cls("ActorSystem")},own{&actorClass},remote{&actorClass},bad{&actorClass},ctrl{&kmg},remoteCtrl{&kmg},badCtrl{&kmg};
 Object unit{&unitClass},remoteUnit{&unitClass},motor{&motorClass},remoteMotor{&motorClass},body{&capsuleClass},remoteBody{&capsuleClass},visual{&colliderClass},hazard{&colliderClass},deadline{&colliderClass},finish{&colliderClass},ground{&colliderClass},preignored{&colliderClass};
 Object list{&cls("List`1","System.Collections.Generic")},gameObj{&gameClass},deadTag{&cls("String","System")},lineTag{&cls("String","System")},finishTag{&cls("String","System")};
 fake::system=&sys;actor=&own;selfF.staticValue=&gameObj;
 for(auto*c:{&ctrl,&remoteCtrl,&badCtrl})set(*c,termF,false);
 set(own,actorControlF,&ctrl);set(own,uidF,std::int64_t(1));set(ctrl,ownerF,&own);set(ctrl,unitF,&unit);
 set(remote,actorControlF,&remoteCtrl);set(remote,uidF,std::int64_t(2));set(remoteCtrl,ownerF,&remote);set(remoteCtrl,unitF,&remoteUnit);
 set(bad,actorControlF,&badCtrl);set(bad,uidF,std::int64_t(3));set(badCtrl,ownerF,&own);
 set(unit,motorF,&motor);set(motor,motorBack,&unit);set(motor,capF,&body);set(unit,backF,&ctrl);set(unit,listF,&list);
 set(remoteUnit,motorF,&remoteMotor);set(remoteMotor,motorBack,&remoteUnit);set(remoteMotor,capF,&remoteBody);
 visual.ownerGo=&remote;remote.components={&visual,&body}; // shared local body must be excluded
 body.ownerGo=&own;remoteBody.ownerGo=&remoteMotor; // explicit motor capsule is outside the visual tree
 lists[&list]={&preignored};
 set(ctrl,deathF,false);set(ctrl,moveF,true);set(ctrl,jumpF,true);set(ctrl,maxHpF,10);set(ctrl,hpF,10);set(gameObj,playerF,&ctrl);
 set(ctrl,dieF,false);set(ctrl,watchF,false);set(ctrl,goalF,false);set(ctrl,lifeF,std::int16_t(0));
 set(gameObj,successF,false);set(gameObj,resultF,std::int32_t(0));set(gameObj,battleF,std::int8_t(5));set(gameObj,tableF,std::uint32_t(120007));set(gameObj,myF,&ctrl);set(gameObj,redF,false);
 set(unit,deadTagF,&deadTag);set(unit,lineTagF,&lineTag);set(unit,finishTagF,&finishTag);
 tags[&hazard]=&deadTag;tags[&deadline]=&lineTag;tags[&finish]=&finishTag;
 actorsArray.size=3;actorsArray.items[0]=&own;actorsArray.items[1]=&remote;actorsArray.items[2]=&bad;
 collidersArray.size=5;collidersArray.items[0]=&hazard;collidersArray.items[1]=&deadline;collidersArray.items[2]=&finish;collidersArray.items[3]=&ground;collidersArray.items[4]=&body;
 auto has=[&](void*p){auto&v=lists[&list];return std::find(v.begin(),v.end(),p)!=v.end();};
 Model m;m.available.fill(true);m.connected=m.controlsAllowed=m.license.valid=true;
 {
 GameBackend backend(featureResolve);auto tick=[&](double t){m.time=t;backend.tick(m,t);};
 backend.toggle(m,Phase);tick(1);assert(!backend.monitorError(Phase,1));assert(has(&remoteBody)&&has(&visual)&&!has(&body));assert(remoteBody.colEnabled&&visual.colEnabled);assert(backend.featureApplied(Phase));
 tick(1.1);assert(lists[&list].size()==3);backend.toggle(m,Phase);assert(lists[&list].size()==1&&has(&preignored));
 // Regression: stunned but alive must keep the guard, rather than drop protection.
 backend.toggle(m,MiniGuard);set(ctrl,lifeF,std::int16_t(4));tick(1.5);assert(has(&hazard)&&backend.featureApplied(MiniGuard));
 set(ctrl,lifeF,std::int16_t(0));backend.toggle(m,MiniGuard);
 // A collider already ignored by the game must remain ignored after our feature stops.
 lists[&list].push_back(&remoteBody);backend.toggle(m,Phase);tick(2);backend.toggle(m,Phase);assert(has(&remoteBody)&&!has(&visual));lists[&list]={&preignored};
 backend.toggle(m,Phase);backend.toggle(m,MiniGuard);tick(3);assert(has(&remoteBody)&&has(&hazard)&&has(&deadline)&&!has(&finish)&&!has(&ground)&&!has(&body));assert(get<bool>(gameObj,redF));assert(backend.featureApplied(MiniGuard));
 backend.toggle(m,Phase);tick(3.1);assert(!has(&remoteBody)&&has(&hazard)); // independent feature ownership
 set(ctrl,dieF,true);set(ctrl,lifeF,std::int16_t(8));tick(4);assert(!has(&hazard)&&!get<bool>(gameObj,redF)&&!backend.featureApplied(MiniGuard));
 set(ctrl,dieF,false);set(ctrl,lifeF,std::int16_t(0));tick(5);assert(has(&hazard)&&get<bool>(gameObj,redF));
 set(ctrl,goalF,true);tick(6);assert(has(&hazard)); // owned finish request alone is not a confirmed result
 set(gameObj,successF,true);tick(6.1);assert(!has(&hazard)&&!get<bool>(gameObj,redF));
 set(gameObj,successF,false);set(gameObj,resultF,1);tick(6.2);assert(!has(&hazard));
 set(gameObj,resultF,0);set(ctrl,goalF,false);tick(7);assert(has(&hazard));
 set(gameObj,battleF,std::int8_t(6));tick(8);assert(!has(&hazard));set(gameObj,battleF,std::int8_t(5));tick(9);assert(has(&hazard));
 auto selected=m.enabled;backend.suspend(10);assert(m.enabled==selected&&!has(&hazard)&&!get<bool>(gameObj,redF));tick(12);tick(13);assert(has(&hazard));
 m.license.valid=false;tick(14);assert(lists[&list].size()==1&&!get<bool>(gameObj,redF));m.license.valid=true;tick(15);assert(has(&hazard));
 // A corrupted/oversized scene result must undo our list edits and red-light latch.
 collidersArray.size=9000;tick(16);assert(backend.monitorError(MiniGuard,16));assert(lists[&list].size()==1&&!get<bool>(gameObj,redF));collidersArray.size=5;
 tick(17);assert(has(&hazard));failRemove=true;backend.toggle(m,MiniGuard);tick(18);assert(lists[&list].size()==1);

 // Current-life proof survives retained history, stun, falling and non-terminal animations.
 backend.toggle(m,MiniGuard);set(ctrl,deathF,true);
 double time=20;
 for(int state:{0,1,2,3,4,5,6,7,14,15,16,100,200,300}){set(ctrl,lifeF,std::int16_t(state));tick(time++);assert(has(&hazard)&&backend.featureApplied(MiniGuard));assert(get<bool>(ctrl,deathF));}
 set(ctrl,lifeF,std::int16_t(0));set(ctrl,hpF,0);tick(time++);assert(!has(&hazard)&&get<int>(ctrl,hpF)==0&&backend.monitorError(MiniGuard,m.time));
 set(ctrl,hpF,10);tick(time++);assert(has(&hazard));set(ctrl,deathF,false);
 // Exercise several actual map class names without claiming real device gameplay.
 for(const char*name:{"MiniGameKMGFogMaze","MiniGameKMGRealBoard","MiniGameKMGCrossyRoad"}){
  auto&mapClass=cls(name,"PlayTogether.MiniGame");mapClass.parent=&gameUnit;Object map{&mapClass};
  set(map,successF,false);set(map,resultF,0);set(map,battleF,std::int8_t(5));set(map,tableF,std::uint32_t(120001));set(map,playerF,&ctrl);selfF.staticValue=&map;
  tick(time++);assert(has(&hazard)&&backend.featureApplied(MiniGuard)&&backend.monitorMapId()==120001);
  set(map,battleF,std::int8_t(6));tick(time++);assert(!has(&hazard));
 }
 selfF.staticValue=&gameObj;tick(time++);assert(has(&hazard));
 assert(overlapQueries>0&&colliderGlobalQueries==0); // no full-scene Collider scan for Guard
 backend.stop(m);assert(!has(&hazard)&&!get<bool>(gameObj,redF));
 }
 assert(roots.empty());
}
