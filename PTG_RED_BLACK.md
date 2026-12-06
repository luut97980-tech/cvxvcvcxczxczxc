# PTG — giao diện đỏ/đen và gia cố xác thực key

Cập nhật: 01/12/2026. Đích: Play Together VNG 2.34.0 (234401).

## Giao diện
- Nền đen, viền/nút/công tắc/thanh kéo đỏ; chữ sáng.
- Tên menu PTG; dòng thông tin Dev:DuyAnh.
- Ẩn menu và nút nổi mặc định. Chạm đồng thời hai ngón, lặp ba lần liên tiếp để hiện; bấm G ở đầu menu để ẩn.
- Giữ bố cục cuộn, chức năng hiện có và cơ chế chia sẻ màn hình hiện có.

## Gia cố key đã thực hiện
- Không tin cờ license_valid, token, thời hạn hay trạng thái lưu trong cấu hình.
- Key, token và mã thiết bị lưu trong Keychain. Lần sau tự kiểm tra token với máy chủ, không hỏi nhập lại nếu còn hợp lệ.
- Chỉ cấp phiên khi HTTP 2xx, JSON ok là boolean true, không có lỗi, có token hợp lệ về định dạng và thời hạn được gửi không âm/hết hạn/sai kiểu.
- release_not_approved bị từ chối. Bỏ hạ build U4.37 xuống U4.36 và đường mở khóa từ phản hồi lỗi.
- Phiên tối đa 300 giây theo đồng hồ đơn điệu; gia hạn tối đa mỗi 120 giây. Thời hạn ngắn hơn từ máy chủ được áp dụng.
- Mạng lỗi không tạo phiên mới hoặc kéo dài phiên cũ. Khi phiên hết hạn, tắt chức năng và dừng backend; tự kiểm tra lại key đã lưu khi mạng phục hồi.
- Xóa/đổi key hủy hiệu lực callback cũ và kiểm tra khởi động đang chờ.
- Kiểm tra quyền trước toggle và trước xử lý backend, không chỉ vô hiệu hóa nút UI.

## Giới hạn thực tế và tương thích máy chủ
Đây là gia cố luồng xác thực client, không phải bảo đảm chống crack tuyệt đối.
Máy chủ cũ dùng HTTP và chưa cung cấp chữ ký phản hồi. Kẻ sửa binary hoặc giả mạo mạng vẫn có thể phá lớp kiểm tra phía client. Không thêm anti-debug/anti-analysis.
Trường image_sha256 cũ được giữ để tương thích API; đó KHÔNG phải chứng thực tính toàn vẹn của bản mới.
Muốn bảo vệ tốt hơn cần triển khai HTTPS và phản hồi có chữ ký phía máy chủ, ràng buộc key/device/build/nonce/expiry. Không có mã nguồn/quyền quản trị máy chủ trong gói này nên chưa triển khai hoặc kiểm chứng phần đó.
Dữ liệu kích hoạt được lưu bằng Keychain, không đồng bộ iCloud, với AfterFirstUnlockThisDeviceOnly. Cấu hình thường không còn ghi key/token. Xem KEYCHAIN_GESTURE.md để biết giới hạn khi đổi cách ký ứng dụng.
API activate phải trả token chuỗi ít nhất 40 ký tự. API check có thể giữ token đang có. Nếu máy chủ trả release_not_approved, quản trị viên phải phê duyệt bản phát hành; menu sẽ không tự bỏ qua lỗi này nữa.

## Build và kiểm chứng
Đây là mã nguồn đầy đủ, CHƯA phải dylib/IPA đã build hoặc ký.
Build trên macOS có Xcode: `bash build_dylib.sh`, hoặc chạy workflow GitHub Actions có sẵn.
Chạy test portable qua CMake với VT_UI_TESTS_ONLY=ON rồi ctest; môi trường lần sửa này dùng g++ trực tiếp vì không có CMake/Xcode.
Kết quả chi tiết: analysis/ptg_portable_tests.txt và VALIDATION_PTG.json.
Các bài test C++ và Python đã qua. Plugin.mm chưa được biên dịch bằng Apple SDK; chưa thử máy chủ thật hoặc iPhone.

## Checklist trên iPhone sau khi build
1. Mở game: menu và nút nổi đều ẩn; chạm đồng thời hai ngón ba lần để mở, kiểm tra PTG / Dev:DuyAnh, cuộn và đóng bằng G.
2. Key sai, hết hạn, bị thu hồi hoặc build chưa duyệt phải giữ các chức năng khóa.
3. Key hợp lệ mở khóa; đổi key khi request đang chạy không được mở khóa lại từ callback cũ.
4. Ngắt mạng lâu hơn 5 phút hoặc đưa app nền quá hạn: các chức năng phải dừng khi trở lại.
5. Khởi động lại: cần xác thực server; sửa cờ lv trong cấu hình không được tự mở khóa.
6. Kiểm tra chat, xoay màn hình, vuốt chuyển ứng dụng và chia sẻ màn hình trên iOS thực tế.
