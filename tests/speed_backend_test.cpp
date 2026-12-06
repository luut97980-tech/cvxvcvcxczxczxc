#include "game_backend.hpp"
#include "fake_il2cpp.hpp"
#include <cassert>
#include <cmath>
#include <limits>
int main(){
 using namespace fake;using namespace vt;using namespace vt::ios;
 auto&base=cls("ActorControl");auto&normal=cls("ActorDefaultControlPlayer");normal.parent=&base;
 auto&mini=cls("ActorMiniGameControl");mini.parent=&base;
 auto&ac=cls("ActorCharacter");auto&sysC=cls("ActorSystem");field(sysC,"Self",0x12,8);
 auto&controlF=field(ac,"actorControl",0x12,8);auto&uid=field(ac,"<SUID>k__BackingField",0x0a,8);
 auto&ownerF=field(base,"actorBase",0x12,8);auto&termF=field(base,"_terminate",2,1);auto&unitF=field(base,"kunit",0x12,8);
 auto&unitC=cls("KinematicControllerUnit","PlayTogether.Kinematic");unitC.parent=&cls("MonoBehaviour","UnityEngine");
 auto&groundF=field(unitC,"_stableMoveSpd",0x0c,4);auto&airF=field(unitC,"_stableAirMoveSpeed",0x0c,4);
 auto&extraF=field(unitC,"_extraSpd",0x0c,4);auto&buffMove=field(unitC,"_buffMoveSpeed",0x0c,4);
 auto&buffAir=field(unitC,"_buffAirMoveSpeed",0x0c,4);auto&jumpF=field(unitC,"_stableJumpSpeed",0x0c,4);
 auto&extraJump=field(unitC,"_extraJump",0x0c,4);auto&buffJump=field(unitC,"_buffJumpSpeed",0x0c,4);
 auto&gravityF=field(unitC,"_stableGravity",0x11,12);auto&buffGravity=field(unitC,"_buffGravity",0x11,12);
 auto&deadF=field(mini,"<IsDeathInGame>k__BackingField",2,1);auto&goalF=field(mini,"<IsGoalIn>k__BackingField",2,1);
 auto&kmg=cls("ActorKMGPlayer");kmg.parent=&mini;
 auto&dieF=field(kmg,"isDie",2,1);auto&stateF=field(kmg,"<CurrentCharacterState>k__BackingField",6,2);
 auto&watchF=field(mini,"<IsUserWatchMode>k__BackingField",2,1);
 Object respawnCtrl{&kmg},newCtrl{&kmg},newUnit{&unitC},newActor{&ac};
 Object sys{&sysC},act{&ac},ctrl{&normal},mc{&mini},u{&unitC},mu{&unitC};
 for(auto*c:{&respawnCtrl,&newCtrl}){set(*c,ownerF,&act);set(*c,termF,false);set(*c,dieF,false);set(*c,watchF,false);set(*c,stateF,std::int16_t(0));set(*c,goalF,false);}
 fake::system=&sys;actor=&act;set(act,controlF,&ctrl);set(act,uid,std::int64_t(42));
 for(auto*c:{&ctrl,&mc}){set(*c,ownerF,&act);set(*c,termF,false);}
 set(ctrl,unitF,&u);set(mc,unitF,&mu);set(mc,deadF,false);set(mc,goalF,false);
 set(u,groundF,5.f);set(u,airF,4.f);set(mu,groundF,10.f);set(mu,airF,8.f);
 struct V3{float x,y,z;};
 for(auto*obj:{&u,&mu,&newUnit}){set(*obj,extraF,8.f);set(*obj,buffMove,1.f);set(*obj,buffAir,2.f);set(*obj,jumpF,5.f);set(*obj,extraJump,6.f);set(*obj,buffJump,1.f);set(*obj,gravityF,V3{0,-10,0});set(*obj,buffGravity,V3{0,1,0});}
 auto close=[](float a,float b){if(std::fabs(a-b)>=0.0001f){std::fprintf(stderr,"speed mismatch actual=%f expected=%f\n",a,b);}assert(std::fabs(a-b)<0.0001f);};
 assert(speedFromStored(10,true)==100&&speedFromStored(15,true)==150&&speedFromStored(100,true)==1000);
 assert(speedFromStored(101)==101&&speedFromStored(999)==999&&speedFromStored(-1)==100);
 assert(speedFromStored(std::numeric_limits<std::int64_t>::max(),true)==1000);
 Model m;m.available.fill(true);m.connected=m.controlsAllowed=m.license.valid=true;m.lobbySpeedHundredths=120;m.gameSpeedHundredths=150;
 {
 GameBackend b(resolve);auto tick=[&](double t){m.time=t;b.tick(m,t);};
 b.toggle(m,Speed);tick(1);close(get<float>(u,groundF),6.f);close(get<float>(u,airF),4.8f);
 close(get<float>(u,jumpF),6.f);close(get<float>(u,buffJump),1.2f);close(get<V3>(u,gravityF).y,-14.4f);close(get<V3>(u,buffGravity).y,1.44f);
 m.lobbySpeedHundredths=101;tick(1.1);close(get<float>(u,groundF),5.05f);close(get<float>(u,jumpF),5.05f);close(get<V3>(u,gravityF).y,-10.201f);
 tick(1.2);close(get<float>(u,groundF),5.05f); // 1.01 stays exact without compounding
 m.lobbySpeedHundredths=120;
 tick(2);close(get<float>(u,groundF),6.f); // never multiply our own write
 m.lobbySpeedHundredths=130;tick(3);close(get<float>(u,groundF),6.5f);
 set(u,groundF,7.f);tick(4);close(get<float>(u,groundF),9.1f); // follow new game baseline
 b.toggle(m,Speed);close(get<float>(u,groundF),7.f);close(get<float>(u,airF),4.f);close(get<float>(u,jumpF),5.f);close(get<V3>(u,gravityF).y,-10.f);
 b.toggle(m,Speed);tick(5);set(u,groundF,8.f);b.toggle(m,Speed);close(get<float>(u,groundF),8.f); // retain newer external change
 b.toggle(m,Speed);tick(6);set(act,controlF,&mc);tick(7);
 close(get<float>(u,groundF),8.f);close(get<float>(mu,groundF),15.f);assert(m.speedInGame);
 set(mc,deadF,true);tick(8);close(get<float>(mu,groundF),10.f);
 set(mc,deadF,false);tick(9);close(get<float>(mu,groundF),15.f);
 m.license.valid=false;tick(10);close(get<float>(mu,groundF),10.f);
 m.license.valid=true;tick(11);close(get<float>(mu,groundF),15.f);
 b.suspend(12);close(get<float>(mu,groundF),10.f);tick(14);close(get<float>(mu,groundF),10.f);tick(14.8);close(get<float>(mu,groundF),15.f);
 m.gameSpeedHundredths=100;tick(15);close(get<float>(mu,groundF),10.f);
 m.gameSpeedHundredths=150;tick(16);b.stop(m);close(get<float>(mu,groundF),10.f);assert(!m.enabled[Speed]);
 // Invalid values must not be propagated.
 set(mu,groundF,std::numeric_limits<float>::quiet_NaN());b.toggle(m,Speed);tick(17);assert(std::isnan(get<float>(mu,groundF)));b.stop(m);
 set(mu,groundF,10.f);b.toggle(m,Speed);tick(18);close(get<float>(mu,groundF),15.f);
 // R7 regression: IsDeathInGame can remain set after the current life is active again.
 set(respawnCtrl,unitF,&mu);set(act,controlF,&respawnCtrl);set(respawnCtrl,deadF,false);tick(20);
 set(respawnCtrl,deadF,true);set(respawnCtrl,dieF,true);set(respawnCtrl,stateF,std::int16_t(8));tick(21);close(get<float>(mu,groundF),10.f);
 set(respawnCtrl,dieF,false);set(respawnCtrl,stateF,std::int16_t(12));tick(22);close(get<float>(mu,groundF),10.f);
 set(respawnCtrl,stateF,std::int16_t(0));tick(23);close(get<float>(mu,groundF),15.f);assert(m.enabled[Speed]);
 tick(24);close(get<float>(mu,groundF),15.f); // no compounding after respawn
 // A stale flag is ignored only with positive current-life evidence.
 set(respawnCtrl,stateF,std::int16_t(99));tick(25);close(get<float>(mu,groundF),10.f);
 set(respawnCtrl,stateF,std::int16_t(0));set(respawnCtrl,watchF,true);tick(26);close(get<float>(mu,groundF),10.f);
 set(respawnCtrl,watchF,false);tick(27);close(get<float>(mu,groundF),15.f);
 set(respawnCtrl,goalF,true);tick(28);close(get<float>(mu,groundF),10.f);tick(29);close(get<float>(mu,groundF),10.f);
 set(respawnCtrl,goalF,false);tick(30);close(get<float>(mu,groundF),15.f);
 // Old native unit was destroyed during respawn: never access its fields again.
 set(newUnit,groundF,6.f);set(newUnit,airF,4.f);mu.alive=false;
 forbiddenFieldOwner=&mu;forbiddenFieldAccesses=0;set(respawnCtrl,unitF,&newUnit);tick(31);
 close(get<float>(newUnit,groundF),9.f);close(get<float>(newUnit,airF),6.f);assert(forbiddenFieldAccesses==0);
 forbiddenFieldOwner=nullptr;mu.alive=true;set(mu,groundF,10.f);set(mu,airF,8.f);
 // Replacement actor/controller keeps the selected factor after its settle interval.
 set(newActor,controlF,&newCtrl);set(newActor,uid,std::int64_t(43));set(newCtrl,ownerF,&newActor);set(newCtrl,unitF,&newUnit);
 set(newCtrl,deadF,true);actor=&newActor;tick(32);close(get<float>(newUnit,groundF),6.f);
 tick(33);close(get<float>(newUnit,groundF),9.f);assert(m.gameSpeedHundredths==150&&m.enabled[Speed]);
 // Turning Speed off during death must remain off when the life resumes.
 set(newCtrl,dieF,true);set(newCtrl,stateF,std::int16_t(8));tick(34);b.toggle(m,Speed);
 set(newCtrl,dieF,false);set(newCtrl,stateF,std::int16_t(0));tick(35);close(get<float>(newUnit,groundF),6.f);assert(!m.enabled[Speed]);
 b.stop(m);

 }
 close(get<float>(mu,groundF),10.f);assert(roots.empty());
}
