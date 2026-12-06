#pragma once
#ifndef VT_FEATURE_KEYS_R59_DEFINED
#define VT_FEATURE_KEYS_R59_DEFINED
namespace vt {
// Slot 2 remains reserved to avoid reinterpreting older feature arrays.
enum Feature {Esp,Line,SpamJump,AutoReady,AutoHammer,Speed,Phase,MiniGuard,FeatureCount};
static_assert(FeatureCount==8);
}
#endif
#include "imgui.h"
#include "speed_precision.hpp"
#include <array>
#include <cstdint>
#include <functional>
#include <string>
#include <vector>
namespace vt::ios {
struct LicenseInfo {
    bool valid = false;
    std::string key;
    std::string token;
    std::string statusText = "Chưa kích hoạt key";
    std::int64_t expiresAt = 0;
    std::int64_t remainingSeconds = 0;
};
struct Model {
    std::string miniGuardStatus;
    std::array<bool,FeatureCount> floatingEnabled=[] {std::array<bool,FeatureCount> v{};v[Speed]=true;return v;}();
    std::array<ImVec2,FeatureCount> floatingPos=[] {std::array<ImVec2,FeatureCount> v{};v.fill({-1,-1});return v;}();
    std::array<ImVec2,FeatureCount> floatingMin{},floatingMax{};
    bool visible = false, connected = false, controlsAllowed = false, suppressActions = false;
    bool sliderActive = false, showDetails = false;
    bool collapsedLauncherAvailable = false; // Enabled after the first menu opening.
    bool speedInGame = false;
    int lobbySpeedHundredths = 100, gameSpeedHundredths = 100;
    ImVec2 speedButtonPos{-1.f,-1.f}, speedButtonMin{}, speedButtonMax{};
    bool jumpPressed = false;
    ImVec2 jumpButtonPos{-1.f, -1.f};
    bool antiCapture = true; // Requests secure canvas exclusion; local overlay stays visible.
    bool captureProtectionUnavailable = false;
    float scale = 1.f, opacity = .96f, scrollDelta = 0.f;
    std::array<bool, FeatureCount> enabled{}, available{};
    ImVec2 windowMin{}, windowMax{}, insetMin{}, insetMax{};
    ImVec2 floatingButtonPos{-1.f, -1.f}; // Movable floating Menu button position
    ImVec2 prevFloatingButtonPos{-1.f, -1.f};
    ImVec2 menuWindowPos{-1.f, -1.f};     // Movable main menu position
    ImVec2 prevMenuWindowPos{-1.f, -1.f};
    std::string toast, player; double time = 0, toastUntil = 0;
    double jumpIntervalMs = 20.;
    double hammerDelayMs = 0.;
    ImVec2 contentMin{}, contentMax{};
    std::string status = "Chưa kết nối game", diagnostic = "PTG iOS R7 • Chưa kiểm tra runtime.";
    LicenseInfo license;
    char keyInput[64] = {};
};
struct Actions {
    std::function<void(int)> toggle;
    std::function<void(int, double)> number;
    std::function<void()> save, diagnostic;
    std::function<void(const std::string&)> activateKey;
    std::function<void()> pasteKey;
    std::function<void()> clearKey;
    std::function<void()> promptKeyInput;
    std::function<void(bool)> toggleAntiCapture;
};
void sanitize(Model&);
void style();
void draw(Model&, const Actions&);
bool acceptsPoint(const Model&, ImVec2);
}
