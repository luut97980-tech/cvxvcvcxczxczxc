#define VT_MENU_HAS_SPEED 1
#include "mobile_menu.hpp"
#include "floating_features.hpp"
#include "imgui_internal.h"
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
namespace vt::ios {
namespace {
constexpr ImVec4 red{.94f,.075f,.19f,1};
float safe(float v,float d,float lo,float hi){return std::isfinite(v)?std::clamp(v,lo,hi):d;}
bool allowTap(const Model&m){return !m.suppressActions&&ImGui::GetIO().MouseDragMaxDistanceSqr[0]<=144.f;}
bool button(const Model&m,const char*label,ImVec2 size,bool primary=false){
    if(primary)ImGui::PushStyleColor(ImGuiCol_Button,red);
    bool hit=ImGui::Button(label,size)&&allowTap(m);
    if(primary)ImGui::PopStyleColor();
    return hit;
}
// Vector line icons: no dependency on an icon font or platform glyph coverage.
void icon(ImVec2 p,int kind,ImU32 col,float z=1.f){
    auto*d=ImGui::GetWindowDrawList();const float r=7*z,t=1.5f*z;
    if(kind==0){d->AddCircle(p,r,col,20,t);d->AddCircleFilled(p,2*z,col);d->AddLine({p.x-10*z,p.y},{p.x-7*z,p.y},col,t);d->AddLine({p.x+7*z,p.y},{p.x+10*z,p.y},col,t);}
    else if(kind==1){ImVec2 a{p.x-6*z,p.y+6*z},b{p.x+6*z,p.y-6*z};d->AddLine(a,b,col,t);d->AddCircle(a,3*z,col,12,t);d->AddCircle(b,3*z,col,12,t);}
    else if(kind==2){d->AddLine({p.x-6*z,p.y+8*z},{p.x-6*z,p.y-8*z},col,t);d->AddRect({p.x-6*z,p.y-8*z},{p.x+7*z,p.y},col,2*z,0,t);}
    else if(kind==3){d->AddLine({p.x-5*z,p.y+7*z},{p.x+4*z,p.y-3*z},col,3*z);d->AddLine({p.x-2*z,p.y-7*z},{p.x+8*z,p.y+1*z},col,4*z);}
    else {d->AddCircle(p,r,col,20,t);d->AddLine(p,{p.x+4*z,p.y-4*z},col,t);}
}
void card(const char*id,const char*title,int glyph,float height,float z){
    ImGui::PushStyleVar(ImGuiStyleVar_WindowPadding,{12,10});
    ImGui::BeginChild(id,{0,height},ImGuiChildFlags_Borders,ImGuiWindowFlags_NoScrollbar|ImGuiWindowFlags_NoScrollWithMouse);
    auto p=ImGui::GetCursorScreenPos();icon({p.x+9*z,p.y+9*z},glyph,IM_COL32(240,242,247,255),z);
    ImGui::SetCursorPosX(ImGui::GetCursorPosX()+26*z);ImGui::TextUnformatted(title);
    ImGui::Spacing();ImGui::Separator();ImGui::Spacing();
}
void endCard(){ImGui::EndChild();ImGui::PopStyleVar();}
bool toggleRow(Model&m,const char*label,int glyph,bool value,bool enabled,float z){
    ImGui::BeginDisabled(!enabled);
    auto p=ImGui::GetCursorScreenPos();float w=ImGui::GetContentRegionAvail().x,h=34*z;
    bool hit=ImGui::InvisibleButton(label,{w,h})&&allowTap(m)&&enabled;
    auto*d=ImGui::GetWindowDrawList();
    if(ImGui::IsItemHovered())d->AddRectFilled(p,{p.x+w,p.y+h},IM_COL32(39,39,47,200),6);
    ImU32 col=ImGui::GetColorU32(enabled?ImGuiCol_Text:ImGuiCol_TextDisabled);
    icon({p.x+10*z,p.y+h*.5f},glyph,col,z);
    d->AddText({p.x+29*z,p.y+(h-ImGui::GetFontSize())*.5f},col,label);
    ImVec2 q{p.x+w-42*z,p.y+(h-22*z)*.5f};
    d->AddRectFilled(q,{q.x+42*z,q.y+22*z},ImGui::GetColorU32(value&&enabled?red:ImVec4(.23f,.23f,.27f,1)),11*z);
    d->AddCircleFilled({q.x+(value?31:11)*z,q.y+11*z},8*z,ImGui::GetColorU32(ImVec4(.98f,.98f,1,enabled?1.f:.45f)));
    ImGui::EndDisabled();return hit;
}
void feature(Model&m,const Actions&a,int id,const char*label,int glyph,float z){
    if(toggleRow(m,label,glyph,m.enabled[id],m.available[id]&&m.connected&&m.controlsAllowed&&m.license.valid,z)&&a.toggle)a.toggle(id);
}
}
void sanitize(Model&m){
#if VT_MENU_HAS_SPEED
    m.lobbySpeedHundredths=std::clamp(m.lobbySpeedHundredths,100,1000);m.gameSpeedHundredths=std::clamp(m.gameSpeedHundredths,100,1000);
#endif
    m.scale=safe(m.scale,1,.85f,1.25f);m.opacity=safe(m.opacity,.98f,.65f,1);
    m.hammerDelayMs=std::isfinite(m.hammerDelayMs)?std::clamp(m.hammerDelayMs,0.,1000.):0.;
    // Slot 2 is reserved for compatibility with old settings; it cannot be activated.
    m.enabled[SpamJump]=false;m.available[SpamJump]=false;m.jumpPressed=false;
}

bool acceptsPoint(const Model&m,ImVec2 p){
    if(floatingFeatureAt(m,p)>=0)return true;
    // The collapsed G keeps its own bounds while the main panel is hidden.
#if VT_MENU_HAS_SPEED
    if(p.x>=m.speedButtonMin.x&&p.y>=m.speedButtonMin.y&&p.x<m.speedButtonMax.x&&p.y<m.speedButtonMax.y)return true;
#endif
    if(m.windowMax.x<=m.windowMin.x||m.windowMax.y<=m.windowMin.y)return false;
    return p.x>=m.windowMin.x&&p.y>=m.windowMin.y&&p.x<m.windowMax.x&&p.y<m.windowMax.y;
}
void style(){
    ImGui::StyleColorsDark();auto&s=ImGui::GetStyle();
    s.WindowMinSize={20,20};s.WindowRounding=14;s.ChildRounding=10;s.FrameRounding=7;s.GrabRounding=8;s.ScrollbarRounding=8;
    s.WindowPadding={14,12};s.FramePadding={10,7};s.ItemSpacing={8,6};s.ScrollbarSize=9;s.WindowBorderSize=1;s.ChildBorderSize=1;
    s.Colors[ImGuiCol_WindowBg]={.045f,.047f,.059f,1};s.Colors[ImGuiCol_ChildBg]={.078f,.080f,.098f,1};
    s.Colors[ImGuiCol_Border]={.22f,.22f,.27f,1};s.Colors[ImGuiCol_Separator]={.17f,.17f,.21f,1};
    s.Colors[ImGuiCol_Button]={.14f,.14f,.18f,1};s.Colors[ImGuiCol_ButtonHovered]={.32f,.09f,.15f,1};s.Colors[ImGuiCol_ButtonActive]={.60f,.07f,.16f,1};
    s.Colors[ImGuiCol_CheckMark]=red;s.Colors[ImGuiCol_SliderGrab]=red;s.Colors[ImGuiCol_SliderGrabActive]={1,.3f,.4f,1};
    s.Colors[ImGuiCol_FrameBg]={.18f,.18f,.22f,1};s.Colors[ImGuiCol_FrameBgHovered]={.28f,.17f,.21f,1};s.Colors[ImGuiCol_FrameBgActive]={.4f,.12f,.19f,1};
    s.Colors[ImGuiCol_Text]={.94f,.94f,.97f,1};s.Colors[ImGuiCol_TextDisabled]={.53f,.54f,.61f,1};
    s.Colors[ImGuiCol_ScrollbarBg]={0,0,0,0};s.Colors[ImGuiCol_ScrollbarGrab]={.26f,.26f,.31f,1};s.Colors[ImGuiCol_ScrollbarGrabHovered]={.5f,.1f,.2f,1};s.Colors[ImGuiCol_ScrollbarGrabActive]=red;s.Colors[ImGuiCol_NavHighlight]=red;
}
void draw(Model&m,const Actions&a){
    resetFloatingBounds(m);
    sanitize(m);auto&io=ImGui::GetIO();io.MouseDrawCursor=false;io.FontGlobalScale=m.scale;ImGui::GetStyle().Alpha=m.opacity;m.sliderActive=false;
#if VT_MENU_HAS_SPEED
    m.speedButtonMin=m.speedButtonMax={};
#endif
    ImVec2 origin=m.insetMin,avail{io.DisplaySize.x-origin.x-m.insetMax.x,io.DisplaySize.y-origin.y-m.insetMax.y};
    if(m.visible)m.collapsedLauncherAvailable=true;
    if(!m.visible){
        m.windowMin=m.windowMax={};m.contentMin=m.contentMax={};
        if(!m.collapsedLauncherAvailable||avail.x<60||avail.y<60)return;
        const ImVec2 size{52,52};
        if(!std::isfinite(m.floatingButtonPos.x)||m.floatingButtonPos.x<0||!std::isfinite(m.floatingButtonPos.y))
            m.floatingButtonPos={origin.x+8,origin.y+avail.y-size.y-8};
        m.floatingButtonPos.x=std::clamp(m.floatingButtonPos.x,origin.x,origin.x+avail.x-size.x);
        m.floatingButtonPos.y=std::clamp(m.floatingButtonPos.y,origin.y,origin.y+avail.y-size.y);
        ImGui::SetNextWindowPos(m.floatingButtonPos,ImGuiCond_Always);ImGui::SetNextWindowSize(size);
        ImGui::PushStyleVar(ImGuiStyleVar_WindowPadding,{4,4});
        ImGui::Begin("##PTGCollapsed",nullptr,ImGuiWindowFlags_NoDecoration|ImGuiWindowFlags_NoSavedSettings|ImGuiWindowFlags_NoMove|ImGuiWindowFlags_NoScrollbar);
        m.windowMin=m.floatingButtonPos;m.windowMax={m.windowMin.x+size.x,m.windowMin.y+size.y};
        if(button(m,"G##CollapsedMenu",{44,44},true))m.visible=true;
        ImGui::End();ImGui::PopStyleVar();
        drawFloatingFeatureButtons(m,a,origin,avail);
        return;
    }
    if(avail.x<240||avail.y<180){m.windowMin=m.windowMax={};m.contentMin=m.contentMax={};return;}
    const float z=m.scale;
    const bool landscape=avail.x>avail.y;
    const float width=std::min(landscape?430.f:400.f,avail.x-20.f);
    const float preferred=VT_MENU_HAS_SPEED?960.f:790.f;
    const float height=std::min(preferred,avail.y-20.f);
    if(m.menuWindowPos.x<0)m.menuWindowPos={origin.x+(avail.x-width)*.5f,origin.y+(avail.y-height)*.5f};
    m.menuWindowPos.x=std::clamp(m.menuWindowPos.x,origin.x,origin.x+avail.x-width);m.menuWindowPos.y=std::clamp(m.menuWindowPos.y,origin.y,origin.y+avail.y-height);
    ImGui::SetNextWindowPos(m.menuWindowPos,ImGuiCond_Always);ImGui::SetNextWindowSize({width,height});
    ImGui::PushStyleColor(ImGuiCol_Border,ImVec4(.65f,.07f,.16f,1));
    ImGui::Begin("PTG iOS##Main",nullptr,ImGuiWindowFlags_NoDecoration|ImGuiWindowFlags_NoSavedSettings|ImGuiWindowFlags_NoScrollbar|ImGuiWindowFlags_NoScrollWithMouse|ImGuiWindowFlags_NoMove);
    ImGui::PopStyleColor();
    m.windowMin=ImGui::GetWindowPos();m.windowMax={m.windowMin.x+width,m.windowMin.y+height};
    auto*d=ImGui::GetWindowDrawList();auto p=m.windowMin;
    d->AddRectFilled({p.x+14,p.y+15},{p.x+19,p.y+49},ImGui::GetColorU32(red),2);
    d->AddText(ImGui::GetFont(),24*z,{p.x+29,p.y+10},ImGui::GetColorU32(ImGuiCol_Text),"PTG");
    d->AddText({p.x+29,p.y+17+24*z},ImGui::GetColorU32(red),"Dev:DuyAnh");
    // Compact status stays clear of the G button even at 1.25x text scale.
    const char*status=m.connected?"Đã kết nối":"Chờ";
    float statusX=width-72-ImGui::CalcTextSize(status).x;
    d->AddCircleFilled({p.x+statusX-9,p.y+25},3,m.connected?IM_COL32(65,216,126,255):IM_COL32(136,139,155,255));
    d->AddText({p.x+statusX,p.y+17},ImGui::GetColorU32(ImGuiCol_TextDisabled),status);
    ImGui::SetCursorPos({width-58,12});if(button(m,"G",{44,44},true)){m.visible=false;m.windowMin=m.windowMax={};}
    const float header=std::max(74.f,62*z),footer=58.f;
    ImGui::SetCursorPos({14,header});
    ImGui::PushStyleColor(ImGuiCol_ChildBg,ImVec4(0,0,0,0));
    ImGui::BeginChild("Content",{width-28,std::max(34.f,height-header-footer)},ImGuiChildFlags_None);
    ImGui::PopStyleColor();m.contentMin=ImGui::GetWindowPos();m.contentMax={m.contentMin.x+ImGui::GetWindowWidth(),m.contentMin.y+ImGui::GetWindowHeight()};
    if(m.scrollDelta!=0){ImGui::SetScrollY(std::max(0.f,ImGui::GetScrollY()-m.scrollDelta));m.scrollDelta=0;}
    const float title=42*z;
    if(!m.license.valid){
        card("Activation","KÍCH HOẠT KEY",4,190*z,z);
        if(button(m,"Nhập key bản quyền##KeyInputBox",{-1,34*z})&&a.promptKeyInput)a.promptKeyInput();
        float half=(ImGui::GetContentRegionAvail().x-8)*.5f;
        if(button(m,"Dán từ bộ nhớ",{half,34*z})&&a.pasteKey)a.pasteKey();ImGui::SameLine();
        if(button(m,"Kích hoạt Key",{half,34*z},true)&&a.activateKey)a.activateKey(m.keyInput);
        ImGui::TextWrapped("%s",m.license.statusText.c_str());endCard();
    }
    card("Display","HIỂN THỊ",0,title+84*z,z);
    feature(m,a,Esp,"ESP",0,z);feature(m,a,Line,"Line",1,z);endCard();
    card("MovementGuard","DI CHUYỂN / BẢO VỆ",4,title+(m.enabled[MiniGuard]?132:84)*z,z);
    feature(m,a,Phase,"Xuyên người",1,z);feature(m,a,MiniGuard,"Bất tử mini",4,z);if(m.enabled[MiniGuard]&&!m.miniGuardStatus.empty())ImGui::TextWrapped("%s",m.miniGuardStatus.c_str());endCard();
    drawFloatingSettings(m,a);
    card("Automation","TỰ ĐỘNG",4,title+84*z,z);
    feature(m,a,AutoReady,"Tự sẵn sàng",2,z);feature(m,a,AutoHammer,"Tự động búa",3,z);endCard();
#if VT_MENU_HAS_SPEED
    card("SpeedCard","TỐC ĐỘ",4,title+132*z,z);
    feature(m,a,Speed,"Speed",4,z);
    ImGui::BeginDisabled(!m.license.valid||!m.connected||!m.controlsAllowed||!m.available[Speed]);
    auto speedRow=[&](const char*label,int&value,bool lobby){
        float x=ImGui::GetCursorPosX(),y=ImGui::GetCursorPosY(),w=ImGui::GetContentRegionAvail().x;
        ImGui::SetCursorPos({x,y+6*z});ImGui::TextUnformatted(label);
        ImGui::SetCursorPos({x+w-148*z,y});
        if(button(m,lobby?"-##LobbySpeed":"-##GameSpeed",{34*z,30*z})){value=std::max(100,value-1);if(a.number)a.number(Speed,value/100.);}
        ImGui::SameLine(0,6*z);ImGui::AlignTextToFramePadding();ImGui::Text("%.2fx",value/100.);
        ImGui::SameLine(x+w-34*z);if(button(m,lobby?"+##LobbySpeed":"+##GameSpeed",{34*z,30*z})){value=std::min(1000,value+1);if(a.number)a.number(Speed,value/100.);}
    };
    speedRow("Sảnh",m.lobbySpeedHundredths,true);speedRow("Trò chơi",m.gameSpeedHundredths,false);ImGui::EndDisabled();endCard();
#endif
    card("HammerTiming","ĐỘ TRỄ BÚA",3,title+52*z,z);
    ImGui::BeginDisabled(!m.license.valid||!m.connected||!m.controlsAllowed||!m.available[AutoHammer]);
    float delay=static_cast<float>(m.hammerDelayMs);ImGui::SetNextItemWidth(std::max(30.f,ImGui::GetContentRegionAvail().x-62*z));
    bool changed=ImGui::SliderFloat("##hammer_delay",&delay,0,1000,"%.0f ms",ImGuiSliderFlags_NoInput);m.sliderActive=ImGui::IsItemActive();
    if(changed&&!m.suppressActions){m.hammerDelayMs=std::floor(delay);if(a.number)a.number(AutoHammer,m.hammerDelayMs);}
    ImGui::SameLine();if(button(m,"0 ms##HammerZero",{54*z,30*z})){m.hammerDelayMs=0;if(a.number)a.number(AutoHammer,0);}
    ImGui::EndDisabled();endCard();
    if(m.license.valid){
        card("License","BẢN QUYỀN",4,title+80*z,z);
        ImGui::TextWrapped("%s",m.license.statusText.empty()?"Đã xác thực với máy chủ":m.license.statusText.c_str());
        if(button(m,"Đổi Key bản quyền",{-1,30*z})&&a.clearKey)a.clearKey();endCard();
    }
    card("Utilities","TIỆN ÍCH",4,title+48*z,z);
    const char*cap="Ẩn bản chia sẻ";
    if(toggleRow(m,cap,0,m.antiCapture,true,z)){m.antiCapture=!m.antiCapture;if(a.toggleAntiCapture)a.toggleAntiCapture(m.antiCapture);if(a.save)a.save();}
    endCard();
    if(m.showDetails){
        ImGui::Spacing();ImGui::TextWrapped("%s",m.status.c_str());ImGui::TextDisabled("VNG 2.34.1 • Dev:DuyAnh");
        if(!m.player.empty())ImGui::TextWrapped("UID: %s",m.player.c_str());
        if(m.captureProtectionUnavailable)ImGui::TextWrapped("Menu/ESP có thể xuất hiện trên bản chia sẻ: lớp bảo vệ chưa sẵn sàng.");
    }
    ImGui::EndChild();
    ImGui::SetCursorPos({14,height-48});float half=(width-36)*.5f;
    if(button(m,"Lưu",{half,36},true)&&a.save)a.save();ImGui::SameLine();
    if(button(m,"Chi tiết",{half,36}))m.showDetails=!m.showDetails;
    ImGui::End();
    drawFloatingFeatureButtons(m,a,origin,avail);
}
}
