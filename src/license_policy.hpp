#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>
namespace vt::license {
// Runtime-only grant. A settings file is never an authorization source.
class Session {
    std::uint64_t generation_ = 0;
    double issued_ = 0, deadline_ = 0;
public:
    std::uint64_t begin() { return ++generation_; }
    bool current(std::uint64_t id) const { return id == generation_; }
    void revoke() { ++generation_; issued_ = deadline_ = 0; }
    bool valid(double now) const {
        return std::isfinite(now) && deadline_ > issued_ && now >= issued_ && now < deadline_;
    }
    bool grant(std::uint64_t id, int status, bool ok, bool hasError,
               double now, double ttl, bool verifiedSignature = false) {
        if (!verifiedSignature || !current(id) || status < 200 || status >= 300 || !ok || hasError ||
            !std::isfinite(now) || !std::isfinite(ttl) || ttl <= 0) return false;
        issued_ = now; deadline_ = now + std::min(ttl, 300.0);
        return true;
    }
};
}
