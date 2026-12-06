Ghi chú bản R8: public key đã có sẵn; dùng dylib và manifest revision 8
cùng lần build. Hướng dẫn chức năng mới: HUONG_DAN_FEATURES_R8.txt.

# VNG 2.34.0 — build từ Windows

1. Đưa mã nguồn lên repository của bạn, gồm .github/workflows.
2. Chạy workflow iOS trên runner macOS. Tải artifact mới chứa VTMenu.dylib, menu-build.json và tao_ipa_menu.py.
3. Chạy tao_ipa_menu.py, chọn IPA gốc VNG 2.34.0 (234401), dylib và manifest mới. Không dùng bản quốc tế hoặc dylib 2.33.x.
4. Ký lại IPA bằng chứng chỉ/profile hợp lệ trước khi cài. Giữ bundle VNG.
5. Nếu báo UUID, SHA framework hoặc metadata không khớp, kiểm tra lại bộ đầu vào; không bỏ kiểm tra.

Đây là nguồn chưa được build Xcode/chạy iPhone trong phiên cập nhật. Xem README.md và VALIDATION.json.
