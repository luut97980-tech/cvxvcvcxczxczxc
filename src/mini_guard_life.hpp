#pragma once
#include <cstdint>
#include <initializer_list>
namespace vt::ios::guard {
struct Life {
    bool fieldsReady=false,unitOwnerMatches=false,roundOwnerMatches=false;
    std::uint8_t terminated=1,death=1,goal=1,watch=1,die=1,canMove=0,canJump=0,success=1;
    std::int16_t state=-1;
    std::int32_t maxHp=-1,currentHp=-1,resultStep=-1;
    std::int8_t battle=-1;
};
struct Decision {bool active=false,deathHistory=false,goalRequestOnly=false,lifeEnded=false;const char*reason="Chờ dữ liệu nhân vật";};
inline Decision decide(const Life&g){
    Decision r;
    if(!g.fieldsReady||!g.unitOwnerMatches)return r;
    for(auto b:{g.terminated,g.death,g.goal,g.watch,g.die,g.canMove,g.canJump,g.success})if(b>1){r.reason="Dữ liệu nhân vật không hợp lệ";return r;}
    if(g.resultStep<0||g.resultStep>4||g.maxHp<0||g.currentHp<0){r.reason="Dữ liệu trạng thái chưa hợp lệ";return r;}
    if(g.terminated){r.reason="Controller đang kết thúc";return r;}
    if(g.battle!=5||g.success||g.resultStep){r.reason="Chờ vòng chơi tiếp theo";return r;}
    if(g.watch){r.reason="Đang ở chế độ xem";return r;}
    if(g.die||(g.state>=8&&g.state<=13)||(g.state>=50&&g.state<=54)){r.lifeEnded=g.die||(g.state>=8&&g.state<=11)||g.state==13||g.state==50;r.reason="Đã chết / đang hồi sinh";return r;}
    const bool locomotion=g.state>=0&&g.state<=3;
    const bool liveState=(g.state>=0&&g.state<=7)||(g.state>=14&&g.state<=16)||g.state==100||g.state==200||g.state==300;
    if(!liveState){r.reason="Chờ xác nhận trạng thái sống";return r;}
    if(g.maxHp>0&&g.currentHp<=0){r.lifeEnded=true;r.reason="HP đã hết; chờ hồi sinh";return r;}
    r.goalRequestOnly=g.goal&&g.roundOwnerMatches&&locomotion&&(g.canMove||g.canJump);
    if(g.goal&&!r.goalRequestOnly){r.reason="Đang về đích / chờ kết quả";return r;}
    // Positive current-life state wins over a retained previous-life flag.
    // Never write HP, death, goal, or animation state to manufacture a revival.
    r.deathHistory=g.death!=0;
    r.active=true;r.reason="Đang lọc nguy hiểm phía client";return r;
}
}
