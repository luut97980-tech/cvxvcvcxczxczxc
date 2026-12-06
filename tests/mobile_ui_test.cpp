#define VT_MENU_HAS_SPEED 1
#include "mobile_menu.hpp"
#include "imgui_internal.h"
#include <cassert>
#include <map>
#include <string>
#include <cstdio>
#include <limits>
static std::map<ImGuiID,ImRect>rects;static std::map<ImGuiID,std::string>names;static std::map<std::string,ImRect>items;
void ImGuiTestEngineHook_ItemAdd(ImGuiContext*,ImGuiID id,const ImRect&r,const ImGuiLastItemData*){rects[id]=r;if(names.contains(id))items[names[id]]=r;}
void ImGuiTestEngineHook_ItemInfo(ImGuiContext*,ImGuiID id,const char*l,ImGuiItemStatusFlags){names[id]=l;if(rects.contains(id))items[l]=rects[id];}
void ImGuiTestEngineHook_Log(ImGuiContext*,const char*,...){}
const char*ImGuiTestEngine_FindItemDebugLabel(ImGuiContext*,ImGuiID){return "PTG";}
int main(){using namespace vt::ios;
 Model m;Actions a;int toggles=0,last=-1,saves=0,copies=0,clears=0,pastes=0,activations=0;
 a.toggle=[&](int id){++toggles;last=id;m.enabled[id]=!m.enabled[id];};a.save=[&]{++saves;};a.diagnostic=[&]{++copies;};a.clearKey=[&]{++clears;};a.pasteKey=[&]{++pastes;};a.activateKey=[&](const std::string&){++activations;};
 auto*ctx=ImGui::CreateContext();ctx->TestEngineHookItems=true;auto&io=ImGui::GetIO();io.IniFilename=nullptr;io.LogFilename=nullptr;io.DisplaySize={430,950};io.DeltaTime=1.f/60;
 unsigned char*p;int w,h;io.Fonts->GetTexDataAsRGBA32(&p,&w,&h);io.Fonts->SetTexID(1);style();
 auto frame=[&]{items.clear();rects.clear();ImGui::NewFrame();draw(m,a);ImGui::Render();assert(!items.contains("Spam nhảy")&&!items.contains("##interval")&&!items.contains("Tắt hết"));};
 auto top=[&]{m.scrollDelta=10000;frame();frame();};
 auto shown=[&](const char*l){if(!items.contains(l))return false;auto r=items.at(l);return r.Min.y>=m.contentMin.y&&r.Max.y<=m.contentMax.y;};
 auto bring=[&](const char*l){top();for(int n=0;n<40&&!shown(l);++n){m.scrollDelta=-35;frame();frame();}if(!shown(l)){printf("Cannot reach %s\n",l);fflush(stdout);}assert(shown(l));};
 auto click=[&](const char*l){if(!items.contains(l)){printf("Missing click: %s\n",l);fflush(stdout);}assert(items.contains(l));auto pos=items.at(l).GetCenter();io.AddMousePosEvent(pos.x,pos.y);io.AddMouseButtonEvent(0,false);frame();io.AddMouseButtonEvent(0,true);frame();io.AddMouseButtonEvent(0,false);frame();frame();};
 frame();frame();assert(!m.visible&&!items.contains("G")&&!items.contains("ESP")&&!acceptsPoint(m,{30,30}));
 m.visible=true;frame();frame();bring("Kích hoạt Key");click("Kích hoạt Key");assert(activations==1);bring("Dán từ bộ nhớ");click("Dán từ bộ nhớ");assert(pastes==1);
 bring("ESP");click("ESP");assert(toggles==0);
 m.license.valid=true;m.connected=m.controlsAllowed=true;m.available.fill(true);m.license.statusText="Key hợp lệ";top();
 for(auto pair:{std::pair{"ESP",vt::Esp},std::pair{"Line",vt::Line},std::pair{"Tự sẵn sàng",vt::AutoReady},std::pair{"Tự động búa",vt::AutoHammer}}){bring(pair.first);click(pair.first);assert(last==pair.second);}
 assert(toggles==4);m.suppressActions=true;bring("ESP");click("ESP");assert(toggles==4);m.suppressActions=false;
 m.enabled[vt::SpamJump]=true;m.available[vt::SpamJump]=true;m.jumpPressed=true;frame();assert(!m.enabled[vt::SpamJump]&&!m.available[vt::SpamJump]&&!m.jumpPressed);
 bring("0 ms##HammerZero");m.hammerDelayMs=250;click("0 ms##HammerZero");assert(m.hammerDelayMs==0);
 bring("Đổi Key bản quyền");click("Đổi Key bản quyền");assert(clears==1);
 bring("Ẩn bản chia sẻ");click("Ẩn bản chia sẻ");assert(!m.antiCapture);click("Ẩn bản chia sẻ");assert(m.antiCapture);
 assert(!items.contains("Sao chép chẩn đoán")&&copies==0);
 int before=saves;click("Lưu");assert(saves==before+1);click("Chi tiết");assert(m.showDetails);click("Chi tiết");assert(!m.showDetails);
 // A drag that returns to its origin must not save or toggle anything.
 auto drag=[&](const char*l){auto p=items.at(l).GetCenter();io.AddMousePosEvent(p.x,p.y);frame();io.AddMouseButtonEvent(0,true);frame();io.AddMousePosEvent(p.x+30,p.y+25);frame();io.AddMousePosEvent(p.x,p.y);frame();io.AddMouseButtonEvent(0,false);frame();frame();};
 before=saves;drag("Lưu");assert(saves==before);bring("ESP");int count=toggles;drag("ESP");assert(toggles==count);
 auto enabledBeforeCollapse=m.enabled;count=toggles;
 click("G");frame();frame();assert(!m.visible&&items.contains("G##CollapsedMenu")&&!items.contains("G")&&!items.contains("ESP"));
 assert(m.enabled==enabledBeforeCollapse&&toggles==count);
 auto collapsedCenter=items.at("G##CollapsedMenu").GetCenter();assert(acceptsPoint(m,collapsedCenter));assert(!acceptsPoint(m,{200,200}));
 // Dragging the collapsed control must not open the menu or toggle a feature.
 drag("G##CollapsedMenu");assert(!m.visible&&m.enabled==enabledBeforeCollapse&&toggles==count);
 click("G##CollapsedMenu");frame();frame();assert(m.visible&&items.contains("G")&&m.enabled==enabledBeforeCollapse);
 for(int n=0;n<3;++n){click("G");frame();frame();click("G##CollapsedMenu");frame();frame();assert(m.visible&&m.enabled==enabledBeforeCollapse);}
 // Keep the launcher on screen after rotation, safe-area changes, or stale saved positions.
 click("G");m.floatingButtonPos={9999,9999};io.DisplaySize={896,414};m.insetMin={44,0};m.insetMax={44,21};frame();frame();
 assert(m.windowMin.x>=44&&m.windowMax.x<=852&&m.windowMin.y>=0&&m.windowMax.y<=393);
 click("G##CollapsedMenu");m.insetMin=m.insetMax={};
 for(ImVec2 size:{ImVec2(320,568),ImVec2(375,724),ImVec2(808,375),ImVec2(896,414),ImVec2(1024,768)}){
  io.DisplaySize=size;for(float scale:{.85f,1.f,1.25f}){m.scale=scale;top();assert(items.contains("Lưu")&&items.contains("G"));assert(items["Lưu"].Max.y<=size.y&&m.windowMax.x<=size.x&&m.windowMax.y<=size.y);bring("Tự động búa");count=toggles;click("Tự động búa");assert(toggles==count+1);}
 }
 io.DisplaySize={896,414};m.insetMin={44,0};m.insetMax={44,21};top();assert(m.windowMin.x>=44&&m.windowMax.x<=852&&m.windowMax.y<=393);
 m.hammerDelayMs=std::numeric_limits<double>::quiet_NaN();sanitize(m);assert(m.hammerDelayMs==0);
#if VT_MENU_HAS_SPEED
 io.DisplaySize={1024,1320};m.insetMin=m.insetMax={};m.scale=1;m.menuWindowPos={10,50};m.speedButtonPos={850,100};top();
 bring("+##LobbySpeed");click("+##LobbySpeed");assert(m.lobbySpeedHundredths==101&&m.gameSpeedHundredths==100);
 bring("+##GameSpeed");click("+##GameSpeed");assert(m.gameSpeedHundredths==101);
 m.gameSpeedHundredths=999;click("+##GameSpeed");click("+##GameSpeed");assert(m.gameSpeedHundredths==1000);
 m.gameSpeedHundredths=101;click("-##GameSpeed");click("-##GameSpeed");assert(m.gameSpeedHundredths==100);
 assert(acceptsPoint(m,{860,110}));click("Speed OFF 1.01x##SpeedFloatingToggle");assert(last==vt::Speed);
 m.visible=false;frame();frame();assert(m.speedButtonMax.x>m.speedButtonMin.x&&acceptsPoint(m,{860,110}));
 assert(items.contains("G##CollapsedMenu"));bool speedBefore=m.enabled[vt::Speed];
 click("Speed ON 1.01x##SpeedFloatingToggle");assert(last==vt::Speed&&!m.enabled[vt::Speed]&&!m.visible);
 click("Speed OFF 1.01x##SpeedFloatingToggle");assert(m.enabled[vt::Speed]==speedBefore&&!m.visible);
 count=toggles;drag("Speed ON 1.01x##SpeedFloatingToggle");assert(toggles==count&&!m.visible);
 // Saved positions/rotation cannot make Speed and G overlap or intercept each other's taps.
 m.speedButtonPos=m.floatingButtonPos;frame();frame();
 assert(!(m.speedButtonMin.x<m.windowMax.x&&m.speedButtonMax.x>m.windowMin.x&&m.speedButtonMin.y<m.windowMax.y&&m.speedButtonMax.y>m.windowMin.y));
 for(ImVec2 size:{ImVec2(375,724),ImVec2(896,414)}){
  io.DisplaySize=size;m.insetMin={20,15};m.insetMax={20,20};m.speedButtonPos={9999,9999};frame();frame();
  assert(m.speedButtonMin.x>=20&&m.speedButtonMax.x<=size.x-20&&m.speedButtonMin.y>=15&&m.speedButtonMax.y<=size.y-20);
  assert(items.contains("G##CollapsedMenu"));
 }
 m.license.valid=false;frame();assert(m.speedButtonMax.x==0&&items.contains("G##CollapsedMenu"));

#endif

    // Every selected control remains independently usable after collapsing.
    m.license.valid=m.connected=m.controlsAllowed=true;m.visible=false;m.suppressActions=false;
    m.available.fill(true);m.enabled.fill(false);m.floatingEnabled.fill(true);
    m.floatingPos.fill({-1,-1});m.speedButtonPos={-1,-1};m.lobbySpeedHundredths=m.gameSpeedHundredths=100;
    io.DisplaySize={1024,1320};m.insetMin=m.insetMax={};frame();frame();
    for(int id=0;id<vt::FeatureCount;++id){
        if(!m.available[id])continue;
        assert(m.floatingMax[id].x>m.floatingMin[id].x);
        auto center=ImVec2((m.floatingMin[id].x+m.floatingMax[id].x)*.5f,(m.floatingMin[id].y+m.floatingMax[id].y)*.5f);
        assert(acceptsPoint(m,center));char label[128];
        const char*titles[]={"ESP","Line","Spam nhảy","Tự sẵn sàng","Tự động búa","Speed","Xuyên người","Bất tử mini"};
        if(id==vt::Speed)std::snprintf(label,sizeof(label),"Speed OFF 1.00x##SpeedFloatingToggle");
        else std::snprintf(label,sizeof(label),"%s OFF##Floating%d",titles[id],id);
        click(label);assert(last==id&&m.enabled[id]&&!m.visible);
    }
    bool enabledESP=m.enabled[vt::Esp];m.floatingEnabled[vt::Esp]=false;frame();assert(m.floatingMax[vt::Esp].x==0&&m.enabled[vt::Esp]==enabledESP);
    for(ImVec2 size:{ImVec2(375,724),ImVec2(896,414)}){
        io.DisplaySize=size;m.floatingPos.fill({9999,9999});m.speedButtonPos={9999,9999};frame();frame();
        for(int id=0;id<vt::FeatureCount;++id)if(m.floatingMax[id].x>m.floatingMin[id].x){
            assert(m.floatingMin[id].x>=0&&m.floatingMax[id].x<=size.x&&m.floatingMin[id].y>=0&&m.floatingMax[id].y<=size.y);
            for(int j=0;j<id;++j)if(m.floatingMax[j].x>m.floatingMin[j].x)assert(!(m.floatingMin[id].x<m.floatingMax[j].x&&m.floatingMax[id].x>m.floatingMin[j].x&&m.floatingMin[id].y<m.floatingMax[j].y&&m.floatingMax[id].y>m.floatingMin[j].y));
        }
    }
    m.visible=true;io.DisplaySize={1024,1320};m.scale=1;m.menuWindowPos={-1,-1};m.floatingEnabled[vt::Phase]=false;
    auto bringPin=[&](const char*label){m.scrollDelta=10000;frame();frame();for(int n=0;n<70;++n){if(items.contains(label)&&items.at(label).Min.y>=m.contentMin.y&&items.at(label).Max.y<=m.contentMax.y)return;m.scrollDelta=-25;frame();frame();}assert(false);};
    bringPin("NÚT RỜI");click("NÚT RỜI");bringPin("Nút rời: Xuyên người");int savedBeforePin=saves;bool phaseBeforePin=m.enabled[vt::Phase];click("Nút rời: Xuyên người");assert(m.floatingEnabled[vt::Phase]&&saves==savedBeforePin+1&&m.enabled[vt::Phase]==phaseBeforePin);
    m.license.valid=false;frame();for(auto hi:m.floatingMax)assert(hi.x==0&&hi.y==0);
 ImGui::DestroyContext();
}
