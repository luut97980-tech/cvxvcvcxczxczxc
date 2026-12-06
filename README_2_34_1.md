# PTG VNG 2.34.1 — build 235046

Cập nhật từ dump(10).cs, UnityFramework(8), global-metadata(9).dat, PLAYTOGETHERVNG(1) và Info(5).plist do người dùng cung cấp.

Đã cập nhật version/build, UUID và SHA256 framework, SHA256 metadata dùng khi đóng gói IPA, 9 RVA/guard mã máy và 50 điểm xử lý động. 82 trường đang dùng khớp dump mới và không đổi offset. Kiểm tra 26 API IL2CPP cần thiết có trong framework.

Thông tin hiện tại: analysis/ios_build.json, analysis/update_2_34_1.json, analysis/native_binary_audit.json và VALIDATION_2_34_1.json. Các báo cáo cũ là lịch sử, không chứng minh thử nghiệm trên 2.34.1.

Giữ cấu trúc Menu thường / Menu đỏ và hai lựa chọn Speed / NoSpeed. Không chuyển mã menu Steam PC sang iOS.

Đây là mã nguồn, chưa có VTMenu.dylib mới và chưa có IPA đã ký. Build bằng macOS/Xcode hoặc workflow build-ios.yml có sẵn; sau đó đóng gói bằng tao_ipa_menu.py với IPA VNG 2.34.1 tương ứng và ký lại trước khi cài.

Đã kiểm thử portable trên Linux; chưa chạy Xcode, iPhone hoặc game thực tế. Không khẳng định mọi chức năng chạy thực tế chỉ từ kiểm tra tĩnh.
