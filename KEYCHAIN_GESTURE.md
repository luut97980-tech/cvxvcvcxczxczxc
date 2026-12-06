# PTG — nhớ key và mở menu bằng cử chỉ

Cập nhật 01/12/2026, áp dụng cả Speed và NoSpeed. Tài liệu này thay thế mô tả nút nổi/ghi key trong các ghi chú phiên bản cũ.

## Cách dùng
1. Mở game: không hiện menu hoặc nút G nổi.
2. Dùng HAI ngón chạm cùng lúc rồi nhấc lên, lặp BA lần nhanh liên tiếp. Menu PTG hiện ra.
3. Nhập key lần đầu. Khi máy chủ xác nhận, lưu key/token/mã thiết bị vào Keychain.
4. Lần sau mở game, tự gửi token kiểm tra; chỉ mở khóa sau phản hồi hợp lệ. Không cần nhập lại key còn hạn.
5. Bấm G trong menu để ẩn. Khi cần mở lại, lặp cử chỉ hai ngón ba lần.
6. Đổi Key bản quyền xóa key/token đã nhớ, giữ mã thiết bị. Nếu ghi Keychain thất bại, trạng thái báo lỗi và lần sau có thể vẫn còn dữ liệu trước đó.

## Chi tiết và giới hạn
- Keychain dùng AfterFirstUnlockThisDeviceOnly, synchronizable=false; không cần tải/cài hồ sơ cấu hình.
- Mã thiết bị lần đầu lấy từ cách băm IDFV cũ để giữ liên kết server, sau đó lưu cố định trong Keychain. Nếu IDFV chưa có thì tạo UUID ngẫu nhiên riêng cho ứng dụng.
- Cấu hình cũ được di chuyển vào Keychain; chỉ xóa key khỏi cấu hình sau lần ghi thành công khi khởi động.
- Giữ nguyên phiên xác thực giới hạn 5 phút. Dữ liệu Keychain không phải bằng chứng key còn hạn: vẫn bắt buộc kiểm tra server.
- Token hết hạn/không hợp lệ theo lỗi invalid_token hoặc token_expired được thử kích hoạt lại bằng key đã nhớ. Key bị thu hồi/hết hạn/bản chưa duyệt vẫn bị khóa.
- Lỗi mạng thử lại sau 30 giây; không giữ quyền sau khi phiên hết hạn. Các công tắc đã tắt do hết phiên không tự bật lại.
- Đổi bundle ID, nhóm truy cập Keychain hoặc tài khoản/chứng chỉ ký có thể làm ứng dụng không đọc được mục cũ và cần nhập lại key. Không hứa giữ key qua mọi cách ký/cài lại.
- Nếu Keychain bị khóa/hỏng/thiếu quyền, báo mã lỗi; không tự ghi key ra cấu hình thường để thay thế.
- Cử chỉ đặt trên view cha của game và overlay, không hủy hoặc trì hoãn touch của game. Vì cho phép đồng thời, game vẫn có thể phản ứng với các lần chạm đó.
- Menu ẩn không tự tắt chức năng đã bật. Nút Speed nổi cũng ẩn cùng menu; ESP vẫn theo trạng thái bật/tắt trước đó.
- Máy chủ hiện vẫn dùng HTTP chưa có chữ ký phản hồi: các thay đổi này không phải chống crack tuyệt đối.

## Kiểm chứng
Đã chạy C++ portable và Python: xem analysis/ptg_portable_tests.txt.
Chưa có Xcode/iOS SDK nên chưa biên dịch Plugin.mm, chưa chạy Keychain thật, chưa thử nhận diện cử chỉ hoặc ký IPA trên iPhone.
Build bằng bash build_dylib.sh trên macOS/Xcode hoặc workflow có sẵn. Đã thêm liên kết Security.framework.

Cần thử trên máy: mở game không nút nổi; đúng 2 ngón × 3 lần mới mở; một ngón/2 lần/giữ kéo không mở; G đóng; mở lại app không nhập key; đổi key; hết hạn/thu hồi; offline >5 phút; background/foreground; ký lại; Keychain lỗi; chat/chia sẻ màn hình.

Tài liệu Apple:
- https://developer.apple.com/documentation/security/ksecattraccessibleafterfirstunlockthisdeviceonly
- https://developer.apple.com/documentation/uikit/uitapgesturerecognizer/numberoftouchesrequired
- https://developer.apple.com/documentation/uikit/uitapgesturerecognizer/numberoftapsrequired
