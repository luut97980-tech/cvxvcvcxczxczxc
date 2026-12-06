#include "mini_guard_life.hpp"
#include <cassert>
int main(){
 using namespace vt::ios::guard;Life g;g.fieldsReady=g.unitOwnerMatches=g.roundOwnerMatches=true;
 g.terminated=g.death=g.goal=g.watch=g.die=g.success=0;g.canMove=g.canJump=1;g.state=0;g.maxHp=g.currentHp=10;g.resultStep=0;g.battle=5;
 for(int state:{0,1,2,3,4,5,6,7,14,15,16,100,200,300}){g.state=state;assert(decide(g).active);g.death=1;assert(decide(g).active&&decide(g).deathHistory);g.death=0;}
 for(int state:{8,9,10,11,12,13,50,51,52,53,54,99}){g.state=state;assert(!decide(g).active);}
 g.state=0;g.goal=1;assert(decide(g).active&&decide(g).goalRequestOnly);
 g.roundOwnerMatches=false;assert(!decide(g).active);g.roundOwnerMatches=true;g.resultStep=1;assert(!decide(g).active);g.resultStep=0;g.goal=0;
 g.state=4;g.canMove=g.canJump=0;assert(decide(g).active);g.currentHp=0;assert(!decide(g).active);g.currentHp=10;
 g.die=1;assert(!decide(g).active);g.die=0;g.watch=1;assert(!decide(g).active);g.watch=0;
 g.battle=6;assert(!decide(g).active);g.battle=5;g.terminated=1;assert(!decide(g).active);g.terminated=0;
 g.fieldsReady=false;assert(!decide(g).active);g.fieldsReady=true;g.canJump=2;assert(!decide(g).active);
 g.canJump=0;g.maxHp=g.currentHp=0;assert(decide(g).active); // maps without HP use known live state and flags
}
