#pragma once
#include "mobile_menu.hpp"
#include <algorithm>
#include <cmath>
#include <cstdio>
namespace vt::ios {
inline const char* featureTitle(int id){static constexpr const char*t[]={"ESP","Line","Spam nhảy","Tự sẵn sàng","Tự động búa","Speed","Xuyên người","Bất tử mini"};return id>=0&&id<FeatureCount?t[id]:"";}
inline bool floatingInside(ImVec2 p,ImVec2 lo,ImVec2 hi){return hi.x>lo.x&&hi.y>lo.y&&p.x>=lo.x&&p.y>=lo.y&&p.x<hi.x&&p.y<hi.y;}
inline int floatingFeatureAt(const Model&m,ImVec2 p){for(int i=0;i<FeatureCount;++i)if(floatingInside(p,m.floatingMin[i],m.floatingMax[i]))return i;return -1;}
inline void resetFloatingBounds(Model&m){m.floatingMin.fill({});m.floatingMax.fill({});m.speedButtonMin=m.speedButtonMax={};}
inline void drawFloatingSettings(Model&m,const Actions&a){
    if(!ImGui::CollapsingHeader("NÚT RỜI"))return;
    ImGui::TextWrapped("Chọn chức năng muốn có nút riêng. Nút vẫn hiện khi ẩn menu; kéo để đổi vị trí.");
    bool changed=false;
    for(int id=0;id<FeatureCount;++id){if(!m.available[id])continue;ImGui::PushID(id);bool pin=m.floatingEnabled[id];char label[96];std::snprintf(label,sizeof(label),"Nút rời: %s",featureTitle(id));
        if(ImGui::Checkbox(label,&pin)&&!m.suppressActions&&ImGui::GetIO().MouseDragMaxDistanceSqr[0]<=144){m.floatingEnabled[id]=pin;changed=true;}
        ImGui::PopID();
    }
    if(changed&&a.save)a.save();
}
inline void drawFloatingFeatureButtons(Model&m,const Actions&a,ImVec2 origin,ImVec2 avail){
    resetFloatingBounds(m);
    if(!m.connected||!m.controlsAllowed||!m.license.valid||avail.x<132||avail.y<36)return;
    auto overlaps=[](ImVec2 p,ImVec2 size,ImVec2 lo,ImVec2 hi){return hi.x>lo.x&&hi.y>lo.y&&p.x<hi.x&&p.x+size.x>lo.x&&p.y<hi.y&&p.y+size.y>lo.y;};
    for(int id=0;id<FeatureCount;++id){
        if(!m.floatingEnabled[id]||!m.available[id])continue;
        char label[128];
        if(id==Speed)std::snprintf(label,sizeof(label),"Speed %s %.2fx##SpeedFloatingToggle",m.enabled[id]?"ON":"OFF",(m.speedInGame?m.gameSpeedHundredths:m.lobbySpeedHundredths)/100.);
        else std::snprintf(label,sizeof(label),"%s %s##Floating%d",featureTitle(id),m.enabled[id]?"ON":"OFF",id);
        ImVec2 size{132.f,36};
        if(id==Speed){char visible[48];std::snprintf(visible,sizeof(visible),"Speed %s %.2fx",m.enabled[id]?"ON":"OFF",(m.speedInGame?m.gameSpeedHundredths:m.lobbySpeedHundredths)/100.);size.x=std::min(avail.x,std::max(132.f,ImGui::CalcTextSize(visible).x+2*ImGui::GetStyle().FramePadding.x+6));}
        ImVec2&pos=id==Speed?m.speedButtonPos:m.floatingPos[id];
        if(!std::isfinite(pos.x)||!std::isfinite(pos.y)||pos.x<0)pos={origin.x+avail.x-size.x-4,origin.y+4+42.f*id};
        pos.x=std::clamp(pos.x,origin.x,origin.x+avail.x-size.x);pos.y=std::clamp(pos.y,origin.y,origin.y+avail.y-size.y);
        auto free=[&](ImVec2 p){if(overlaps(p,size,m.windowMin,m.windowMax))return false;for(int j=0;j<id;++j)if(overlaps(p,size,m.floatingMin[j],m.floatingMax[j]))return false;return true;};
        if(!free(pos)){
            if(m.visible)continue;
            bool found=false;
            for(float y=origin.y;y+size.y<=origin.y+avail.y&&!found;y+=42)
                for(float x=origin.x+avail.x-size.x;x>=origin.x;x-=138)if(free({x,y})){pos={x,y};found=true;break;}
            if(!found)continue;
        }
        ImGui::SetNextWindowPos(pos,ImGuiCond_Always);ImGui::SetNextWindowSize(size);ImGui::PushStyleVar(ImGuiStyleVar_WindowPadding,{3,3});
        char window[40];std::snprintf(window,sizeof(window),"##FeatureFloating%d",id);ImGui::Begin(window,nullptr,ImGuiWindowFlags_NoDecoration|ImGuiWindowFlags_NoSavedSettings|ImGuiWindowFlags_NoMove|ImGuiWindowFlags_NoScrollbar);
        m.floatingMin[id]=pos;m.floatingMax[id]={pos.x+size.x,pos.y+size.y};
        if(ImGui::Button(label,{size.x-6,30})&&!m.suppressActions&&ImGui::GetIO().MouseDragMaxDistanceSqr[0]<=144&&a.toggle)a.toggle(id);
        if(id==Speed){m.speedButtonMin=m.floatingMin[id];m.speedButtonMax=m.floatingMax[id];}
        ImGui::End();ImGui::PopStyleVar();
    }
}
}
