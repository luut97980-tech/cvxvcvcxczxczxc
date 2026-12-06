#pragma once
#include <algorithm>
#include <cstdint>
namespace vt::ios {
// Integer hundredths keep repeated +/- taps exact; 100 == 1.00x.
inline int speedFromStored(std::int64_t value,bool legacyTenths=false){
    if(legacyTenths)return int(std::clamp<std::int64_t>(value,10,100)*10);
    return int(std::clamp<std::int64_t>(value,100,1000));
}
}
