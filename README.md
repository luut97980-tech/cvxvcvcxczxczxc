Bản sửa Bất tử mini KMG: đọc FIX_BAT_TU_KMG.txt. Đây là bảo vệ client;
chưa xác nhận bất tử mọi map hoặc chơi trên iPhone thật.

# Features R8 — bản cập nhật hiện tại

Đọc HUONG_DAN_FEATURES_R8.txt để dùng Xuyên người, Bất tử mini, Speed 1–10x
và mục NÚT RỜI. Phần bên dưới giữ hướng dẫn nền của source trước.

> Bản hiện tại: VNG 2.34.1 (235046). Đọc README_2_34_1.md và VALIDATION_2_34_1.json trước; nội dung bên dưới mô tả lịch sử dự án.

# PTG Modern · Dev:DuyAnh

Cập nhật 02/12/2026: giao diện thẻ đỏ–đen, bỏ Spam nhảy / Nhịp nhảy và nút Tắt hết. Xem [MODERN_UI.md](MODERN_UI.md) cho hành vi hiện tại; các ghi chú bên dưới mô tả lịch sử.

# PTG · Dev:DuyAnh

Mới: [nhớ key bằng Keychain và hai ngón chạm ba lần để mở](KEYCHAIN_GESTURE.md). Bản đỏ–đen, nút G để ẩn và gia cố key: xem [PTG_RED_BLACK.md](PTG_RED_BLACK.md). Đây là source chưa build/ký iOS.

# VTMenu iOS — VNG 2.34.0 (234401)

Biến thể: speed. Chỉ hỗ trợ VNG. Gói gồm mã nguồn, chưa có dylib/IPA mới đã build hoặc ký.

## Cập nhật

- Đối chiếu Info(4).plist, dump(7).cs, global-metadata(7).dat, PLAYTOGETHERVNG và UnityFramework(7).
- Bundle chính thức com.vng.playtogether. Giữ alias ptg.vng từ nguồn cũ; từ chối com.haegin.playtogether.
- 82 mục đối chiếu field (74 hằng số) giữ nguyên kiểu và offset. Cập nhật 9 RVA và chữ ký mã máy theo framework mới; 48 dynamic target được đối chiếu bằng metadata, gồm 50 đoạn mã máy khi tính overload.
- Framework ARM64 không mã hóa, UUID c68bbfda60353148a026f084da7e3991, đủ 26 API IL2CPP bắt buộc.
- Công cụ đóng gói kiểm SHA-256 framework và metadata được cung cấp. Không bỏ kiểm tra để ép ghép với bản khác.
- Giữ sửa lỗi chuyển ứng dụng: tạm dừng và giữ công tắc. Giữ cách yêu cầu ẩn overlay trên bản chia sẻ nhưng vẫn hiện trên thiết bị; xem CAPTURE_FIX.md về giới hạn và thử nghiệm cần làm.

## Build và đóng gói

Dùng build_dylib.sh trên macOS có Xcode/iPhoneOS SDK, hoặc workflow .github/workflows/build-ios.yml. Build lại cả VTMenu.dylib và menu-build.json; không dùng dylib phiên bản trước. Dùng tao_ipa_menu.py với IPA gốc VNG 2.34.0 (234401), dylib và manifest mới; ký hợp lệ rồi cài.

## Kiểm tra

```sh
python3 scripts/verify_ios_update.py --vng 'dump(7).cs'
python3 scripts/verify_ios_native.py 'UnityFramework(7)' --output native-audit.json
```

Bản Speed kiểm thêm:

```sh
python3 scripts/verify_speed_layout.py --vng-dump 'dump(7).cs' --vng-framework 'UnityFramework(7)' --output speed-native.json
```

VALIDATION.json ghi các kiểm tra đã chạy. Kiểm thử portable và phân tích tĩnh không chứng minh chạy được trên iPhone, không xác nhận toàn bộ ABI MethodInfo hoặc toàn bộ hành vi game. Chưa chạy Xcode/iPhone; khả năng ẩn ở phía người xem và lỗi gợi ý mật khẩu vẫn cần kiểm tra trên thiết bị. Các PATCH_R*.md và analysis/history_* là lịch sử, không phải chứng nhận cho bản mới.
