struct SpeedFieldPatch {Field field=nullptr;bool vector=false,owned=false,nonnegative=false;std::array<float,3> base{},last{};};
Root speedRoot;
std::vector<SpeedFieldPatch> speedPatches;
std::array<float,3> speedRead(Obj owner,const SpeedFieldPatch&p){
    std::array<float,3> v{};
    if(p.vector){Vec3 x=read<Vec3>(owner,p.field,0x11);v={x.x,x.y,x.z};}else v[0]=read<float>(owner,p.field,0x0c);
    return v;
}
bool speedWrite(Obj owner,const SpeedFieldPatch&p,const std::array<float,3>&v){return p.vector?writeField(owner,p.field,Vec3{v[0],v[1],v[2]}):writeField(owner,p.field,v[0]);}
bool restoreSpeed(){
    Obj owner=speedRoot.get();
    if(owner&&isUnityObject(a.object_get_class(owner))&&!alive(owner)){speedRoot.reset();speedPatches.clear();return true;}
    bool ok=true;
    if(owner)for(auto&p:speedPatches)if(p.owned){try{
        if(speedRead(owner,p)==p.last){if(!speedWrite(owner,p,p.base)||speedRead(owner,p)!=p.base){ok=false;continue;}}
        p.owned=false;
    }catch(...){ok=false;}}
    if(ok){speedRoot.reset();speedPatches.clear();}return ok;
}
void applySpeedMotion(Obj unit,float factor){
    if(unit!=speedRoot.get()){
        if(!restoreSpeed())throw std::runtime_error("Chờ khôi phục Speed controller cũ");
        struct Spec{const char*name;std::size_t offset;bool vector;};
        constexpr Spec specs[]={
            {"_stableMoveSpd",0x48,false},{"_extraSpd",0x50,false},{"_buffMoveSpeed",0x54,false},
            {"_stableAirMoveSpeed",0x7c,false},{"_buffAirMoveSpeed",0x5c,false},
            {"_stableJumpSpeed",0x9c,false},{"_extraJump",0xb0,false},{"_buffJumpSpeed",0x58,false},
            {"_stableGravity",0xc0,true},{"_buffGravity",0x60,true}};
        std::vector<SpeedFieldPatch> fresh;
        for(auto&s:specs){Field f=tryField(a.object_get_class(unit),s.name);
            if(!f||a.type_get_type(a.field_get_type(f))!=(s.vector?0x11:0x0c)||(a.field_get_offset&&a.field_get_offset(f)!=s.offset))throw std::runtime_error(std::string("Sai layout Speed: ")+s.name);
            SpeedFieldPatch p;p.field=f;p.vector=s.vector;p.nonnegative=!s.vector&&std::strncmp(s.name,"_buff",5)!=0;fresh.push_back(p);
        }
        speedRoot.set(a,unit);speedPatches=std::move(fresh);
    }
    std::vector<std::array<float,3>> observed,bases,desired;
    for(auto&p:speedPatches){
        auto current=speedRead(unit,p),base=p.owned&&current==p.last?p.base:current,target=base;
        for(int i=0;i<(p.vector?3:1);++i){
            if(!std::isfinite(current[i])||!std::isfinite(base[i])||std::fabs(base[i])>10000||(p.nonnegative&&(base[i]<0||current[i]<0)))throw std::runtime_error("Giá trị Speed không hợp lệ");
            target[i]*=p.vector?factor*factor:factor;
            if(!std::isfinite(target[i])||std::fabs(target[i])>10000)throw std::runtime_error("Speed vượt giới hạn dữ liệu");
        }
        observed.push_back(current);bases.push_back(base);desired.push_back(target);
    }
    try{for(std::size_t i=0;i<speedPatches.size();++i){auto&p=speedPatches[i];
        if(speedRead(unit,p)!=observed[i])throw std::runtime_error("Game vừa đổi tốc độ; thử lại");
        p.base=bases[i];p.last=desired[i];p.owned=true;
        if(!speedWrite(unit,p,p.last)||speedRead(unit,p)!=p.last)throw std::runtime_error("Không xác nhận được ghi Speed");
    }}catch(...){restoreSpeed();throw;}
}
