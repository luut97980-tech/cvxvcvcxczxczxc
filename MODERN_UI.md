# PTG Modern — 02/12/2026

## Thay đổi đã áp dụng trong mã nguồn
- Giao diện nền đen than, thẻ bo góc, biểu tượng vector, công tắc đỏ và thanh cuộn gọn.
- Thẻ Hiển thị: ESP, Line. Thẻ Tự động: Tự sẵn sàng, Tự động búa.
- Bản Speed giữ thẻ Tốc độ với hai mức độc lập cho Sảnh và Trò chơi; bản NoSpeed không có thẻ này.
- Có Độ trễ búa, Bản quyền, Tiện ích; thanh cuối chỉ còn Lưu và Chi tiết.
- Xóa Spam nhảy và Nhịp nhảy khỏi menu. Gỡ hàm xử lý jumpTick và nhận diện giữ nút nhảy khỏi luồng nhập liệu. Backend không nhận bật chức năng này; cờ cũ bị xóa trước tick.
- Vị trí số 2 trong enum được giữ làm ô dự phòng, để không đổi ID của AutoReady / AutoHammer / Speed hoặc đọc nhầm cấu hình cũ. Đây không phải chức năng còn bật được.
- Gỡ nút Tắt hết và callback UI. Giữ GameBackend::stop cho việc hết hạn key, chuyển trạng thái ứng dụng, giải phóng dữ liệu và khôi phục Speed.
- Giữ chuyển tiếp thao tác menu, vuốt cuộn, kéo đầu menu, Keychain, tự xác thực server và cơ chế chia sẻ màn hình hiện có.
- Nút Speed phụ chỉ hiện khi menu mở và vị trí không đè lên menu chính; luôn có thể bật/tắt trong thẻ Tốc độ.

## Cách dùng
Menu mặc định ẩn. Dùng hai ngón chạm đồng thời ba lần liên tiếp để mở. Bấm G để ẩn. Vuốt vùng nội dung để xem các thẻ phía dưới trên màn hình nhỏ/ngang; đầu và thanh Lưu / Chi tiết đứng yên.
Lưu ghi thiết lập; Chi tiết hiện trạng thái runtime ở cuối vùng cuộn. Key hợp lệ được nhớ bằng Keychain, nhưng vẫn phải được máy chủ xác nhận.

## Kiểm chứng
11 bộ C++ portable (6 Speed, 5 NoSpeed) và 40 test Python đã qua.
UI test kiểm tra mở/ẩn, nhập key, công tắc, nút Lưu, thao tác kéo không kích hoạt nhầm, điều chỉnh Speed, Độ trễ búa, quản lý key, cuộn tới các mục và bố cục 320–1024px với cỡ chữ 0.85–1.25.
Backend test xác nhận không thể kích hoạt Spam nhảy kể cả key hợp lệ hoặc ép lại cờ cũ; vẫn kiểm tra AutoReady/AutoHammer/ESP/Line.
Ảnh PTG_Modern_Preview.png được render từ mobile_menu.cpp với dữ liệu minh họa, không phải ảnh trong game.
Plugin.mm chưa được biên dịch bằng Apple SDK; chưa thử iPhone, Keychain/cử chỉ hoặc server thật. Đây là source đầy đủ, chưa phải IPA/dylib đã ký.
Build bằng bash build_dylib.sh trên macOS/Xcode hoặc workflow có sẵn. Hãy thử portrait/landscape, vuốt/đóng/mở, chat và chia sẻ màn hình trên máy thật sau build.
