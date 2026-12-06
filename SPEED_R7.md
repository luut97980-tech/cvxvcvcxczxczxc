# Speed — VNG 2.34.0 (234401)

Giữ hai mức tốc độ: sảnh và minigame, từ 1.0 đến 2.0 lần, bước 0.1; nút Speed nổi có thể kéo. Không tự bật lại sau khi tiến trình kết thúc. Cần key hợp lệ.

ActorDefaultControlPlayer dùng mức sảnh; ActorMiniGameControl và lớp con dùng mức minigame. Chưa chuyển sang controller minigame thì vẫn dùng mức sảnh dù đang ở tiệc.

Đã đối chiếu dump VNG: ActorControl.kunit ở 0xA0; KinematicControllerUnit._stableMoveSpd ở 0x48 và _stableAirMoveSpeed ở 0x7C, đều kiểu float. Kiểm tra getter native đọc đúng hai offset trong UnityFramework(7). Xem analysis/speed_native_audit.json.

Giữ baseline trên từng instance, không nhân dồn. Khôi phục khi tắt, đặt 1.0, mất key, đổi controller, suspend hoặc dừng backend; minigame tạm dừng khi chết/về đích. Sau chuyển ứng dụng, áp dụng lại khi cảnh và nhân vật hợp lệ.

Không có thử nghiệm thực tế iPhone hoặc bảo đảm về phát hiện/khóa tài khoản. Phân tích tĩnh và fake runtime test không xác minh tốc độ thực trong game.
