#include "license_policy.hpp"
#include <cassert>
#include <limits>
int main(){
 vt::license::Session s;auto id=s.begin();
 assert(!s.valid(1));
 assert(!s.grant(id,200,true,false,100,300));
 assert(!s.grant(id,200,true,false,100,300,false));
 assert(s.grant(id,200,true,false,100,300,true));
 assert(s.valid(399.9)&&!s.valid(400));
 auto next=s.begin();assert(!s.grant(id,200,true,false,200,300,true));
 assert(!s.grant(next,403,true,false,200,300,true));
 assert(!s.grant(next,200,true,true,200,300,true));
 assert(!s.grant(next,200,false,false,200,300,true));
 assert(!s.grant(next,200,true,false,200,-1,true));
 assert(!s.grant(next,200,true,false,200,std::numeric_limits<double>::quiet_NaN(),true));
 assert(!s.grant(next,200,true,false,200,std::numeric_limits<double>::infinity(),true));
 assert(s.grant(next,200,true,false,400,999999,true));assert(!s.valid(700));
 s.revoke();assert(!s.valid(405)&&!s.grant(next,200,true,false,405,300,true));
}
