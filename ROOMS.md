# Phòng đấu online · WebSocket v2

## Chạy trên máy

Chạy từ `pixel-vfx-server` với Godot 4.8, Node.js 24 và MongoDB. Đưa `node` vào PATH. Server dùng mã mô phỏng và hình va chạm, không cần tài nguyên đồ họa hay bước import.

```sh
npm ci --prefix server/db
godot --headless --script server/main.gd -- --bind=127.0.0.1 --port=24580
```

Từ `pixel-vfx-server`, chạy `godot --headless --fixed-fps 60 --script tools/check_simulation.gd` để kiểm tra kỹ năng của sáu tướng. Chạy các lệnh Node.js từ thư mục server. Các bài kiểm thử giao diện và kết nối client chạy từ `pixel-vfx-codex/SpellboundArena-Godot`. Khi đổi luật chơi hoặc giao thức, kiểm tra tính tương thích giữa client và server. Không chép đè thư mục scripts của server bằng mã client.

## Địa chỉ kết nối của client

Trong `pixel-vfx-codex/SpellboundArena-Godot`, chép `.env.example` thành `.env` cạnh `project.godot` nếu chưa có tệp này. Tài khoản, phòng online và chỉ báo phản hồi đều dùng chung giá trị sau khi khởi động game.

```dotenv
GAME_SERVER_URL=ws://127.0.0.1:24580
```

Biến môi trường cùng tên được ưu tiên. Khi chạy từ dự án, game đọc `res://.env`. Plugin `addons/server_address` đưa riêng URL công khai vào bản xuất. Trên desktop có thể đặt `.env` cạnh tệp thực thi để ghi đè URL đã đóng gói. Thiếu hoặc sai URL sẽ hiện cảnh báo và vẫn cho phép chơi cục bộ. Cấu hình này chỉ đặt đích kết nối của client. Server dùng `--bind` và `--port`.

Mở hai phiên game, chọn hai tướng khác nhau trong **Tạo phòng**. Ở phiên chủ, chọn bản đồ và bot, chừa ô cho khách rồi chọn **Phòng online → Tạo mã phòng**. Ở phiên khách, chọn **Phòng online**, nhập mã và chọn ô trống. Khi khách bấm **Sẵn sàng**, chủ có thể bấm **Bắt đầu**. Mỗi lần sửa đội hình hoặc đổi bản đồ, khách xác nhận lại. Bấm vào tên bản đồ để đổi, vào bot để xóa hoặc ô trống để thêm bot thường. Muốn đặt tướng và độ khó cụ thể, cấu hình bot trước khi tạo mã.

Nút bắt đầu ở màn hình phòng cục bộ vẫn chạy trên máy. Chế độ online lưu thống kê riêng cho người đăng nhập. Phòng chỉ tồn tại trong bộ nhớ. Nếu một người rời giữa trận, trận kết thúc cho cả phòng. Chưa có nối lại hoặc thay người mất kết nối bằng bot.

## Tài khoản online

Chọn **Hồ sơ · Tài khoản → Tài khoản** hoặc **Tạo phòng → Phòng online → Tài khoản**. Dùng tên 3–16 ký tự a–z, số hoặc dấu gạch dưới. Tên được chuyển thành chữ thường. Mật khẩu dài ít nhất 6 ký tự và tối đa 128 byte UTF-8. Có thể dùng chế độ khách.

Godot chạy server/accounts.mjs dưới dạng tiến trình con, liên lạc qua đường ống riêng. Node.js 24 lưu tài khoản trong MongoDB. Không ghi mật khẩu hoặc mã phiên vào tệp cấu hình client. Mã phiên chỉ dùng với máy chủ đã đăng nhập, tối đa 8 giờ. Khởi động lại server hoặc đổi mật khẩu sẽ vô hiệu hóa các phiên cũ. Khi thoát ứng dụng cần đăng nhập lại. Khi triển khai qua Internet dùng wss:// và không ghi nội dung WebSocket vào log.

Tên trên ô phòng do server gán. Một tài khoản chỉ chiếm một ô trong mỗi phòng. Thống kê tính cả trận với bot, bỏ qua tập tự do và các trận bị hủy giữa chừng. Chưa có khôi phục mật khẩu.

### Tiến trình theo tài khoản

Hồ sơ khách giữ trong tệp cục bộ. Đăng nhập hoặc đăng ký sẽ chuyển sang hồ sơ riêng trên MongoDB. Tài khoản chưa có tiến trình bắt đầu ở cấp 1. Game không tự nhập vàng, tướng hay thiên phú của khách. Đăng xuất khôi phục hồ sơ khách. Đăng nhập trên thiết bị khác hoặc mở lại trang tài khoản để lấy bản mới.

Trường players.progress lưu vàng, XP, tướng đã mở, điểm thiên phú đã dùng, nhiệm vụ, điểm danh, thành tựu, tiến độ Vượt ải, kỷ lục Sinh tồn và trang bị, cổ vật của trận PvE gần nhất. Hiệu ứng trang bị hết khi kết thúc trận. Quà ngày của tài khoản online làm mới lúc 0 giờ UTC+7.

Client gửi account_progress kèm token, key, rev và action. Các thao tác gồm claim, buy, learn, refund, begin và finish. Server tính thưởng theo luật dùng chung trong scripts/account.gd. MongoDB chỉ ghi khi phiên bản khớp. Gửi lại giao dịch vừa lưu không cộng thêm thưởng. Nếu mất mạng khi lưu, chọn Thử lại trước khi thoát. Bỏ qua hoặc đóng ứng dụng có thể mất thay đổi chưa được xác nhận. Trận PvE chạy trên thiết bị, server có kiểm tra dữ liệu đầu vào nhưng chưa mô phỏng lại trận để xác minh từng lần hạ địch.

### MongoDB

Chép `server/db/.env.example` thành `server/db/.env` để thay đổi cấu hình. Biến môi trường tiến trình được ưu tiên. Khởi động lại server sau khi chỉnh. Tệp này chỉ dành cho máy chủ, không đưa URI vào tệp .env của game.

```dotenv
# Cấu hình Cloudinary
CLOUDINARY_CLOUD_NAME=
CLOUDINARY_API_KEY=
CLOUDINARY_API_SECRET=

# MongoDB Integration Config local
MONGODB_URI=mongodb://127.0.0.1:27017/spellbound_arena
MONGODB_USER=
MONGODB_PASSWORD=
MONGODB_AUTH_SOURCE=admin
```

Tên database trong MONGODB_URI được ưu tiên. Nếu URI không có tên database, server dùng MONGODB_DB cũ hoặc spellbound_arena. Để trống MONGODB_USER và MONGODB_PASSWORD khi MongoDB local không yêu cầu xác thực hoặc khi URI đã chứa thông tin đăng nhập. Khi có MONGODB_USER, server truyền thông tin đăng nhập và MONGODB_AUTH_SOURCE (mặc định admin) cho driver.

Ba biến Cloudinary được đọc trong server/db/config.mjs qua config.cloudinary. Có thể để trống khi chưa dùng. Server chưa tải tệp lên Cloudinary.

Server tạo chỉ mục duy nhất cho players.name. Salt và hash lưu dạng BSON Binary. Các trường wins, losses, draws được tăng bằng $inc. Kiểm tra dòng `MongoDB accounts ready` khi khởi động. Server không tự nhập tệp SQLite cũ. Khi ghi kết quả thất bại, server ghi lỗi vào log và chưa có hàng đợi phát lại.

Kiểm thử tài khoản dùng server riêng với collection players_test, có chỉ mục TTL dọn bản ghi sau khoảng một giờ. Chạy các lệnh kiểm tra ở terminal khác sau khi server sẵn sàng.

```sh
godot --headless --script server/main.gd -- --port=24581 --test-match
node tools/check_accounts.mjs
node tools/check_progress.mjs
node tools/check_server.mjs ws://127.0.0.1:24581
godot --headless --script tools/check_identity.gd -- --test-match
```

## Tài khoản admin mặc định

Đặt `ADMIN_USERNAME=admin` và `ADMIN_PASSWORD` trong `server/db/.env` hoặc trong biến môi trường của server. Dùng tên từ 3 đến 16 ký tự gồm chữ cái ASCII, số và dấu gạch dưới. Server chuyển tên thành chữ thường. Mật khẩu cần ít nhất 6 ký tự, tối đa 128 byte. Để trống mật khẩu để bỏ qua khởi tạo.

Khi kết nối MongoDB, server tạo tài khoản nếu tên chưa tồn tại. Nếu trùng tên người chơi, server ghi cảnh báo và giữ nguyên tài khoản đó. Chế độ `--test-match` bỏ qua khởi tạo. Sau khi đăng nhập lần đầu, hãy đổi mật khẩu trong game và xóa giá trị `ADMIN_PASSWORD` khỏi môi trường. Đổi hoặc xóa biến này không đặt lại mật khẩu hay thu hồi quyền của tài khoản đã tạo.

Phản hồi `account_ok` và phiên đăng nhập trên server có trường `role` là `admin` hoặc `player`. Hiện chưa có lệnh quản trị riêng. Kiểm tra bằng `node server/db/check_admin.mjs` với MongoDB local tại cổng 27017 cho phép tạo và xóa database thử nghiệm.

## Đưa lên VPS

Xem [quy trình CI/CD theo mẫu Igen-ERP](CICD.md) để kiểm thử, triển khai bằng Docker Compose và quay lại bản trước khi có lỗi.

Chép project `pixel-vfx-server` lên máy có Godot 4.8 và chạy như trên. Giữ server ở loopback, đặt reverse proxy hỗ trợ WebSocket và TLS phía trước. Ví dụ Caddyfile sau dùng tên miền mẫu, thay bằng tên miền đã trỏ về VPS.

```
arena.example.com {
    reverse_proxy 127.0.0.1:24580
}
```

Đặt `GAME_SERVER_URL=wss://arena.example.com` trong `.env` trước khi xuất bản mobile. Địa chỉ `ws://127.0.0.1:24580` chỉ dùng cho client trên cùng máy. Đây là bản thử nghiệm cho phòng riêng, mã mời không xác minh danh tính. Chưa kiểm thử tải trên VPS. Mặc định tối đa 96 kết nối, 32 phòng chờ và 4 trận chạy đồng thời. Theo dõi CPU, RAM, độ trễ trước khi tăng giới hạn. Dùng tài khoản hệ điều hành riêng cho tiến trình, giữ cổng 24580 nội bộ.

## Bản đồ và đội hình

| map | Tên |
|---|---|
| 0 | Đền Đông Sơn |
| 1 | Lò Rèn Phù Đổng |
| 2 | Hồ Tây Băng Giá |
| 3 | Cầu Nhật Nguyệt |

Ô 0–2 thuộc đội xanh, 3–5 thuộc đội đỏ. Giữ nguyên chỉ số ô khi có chỗ trống. Mỗi tướng xuất hiện tối đa một lần. Mã tướng 0–5 theo thứ tự Lạc An, Phù Đổng, Mị Nương, Trần Bình, Sơn Tinh, Yết Kiêu. Độ khó bot 0 Dễ, 1 Thường, 2 Khó, 3 Ngẫu nhiên. Khi bắt đầu, máy chủ bốc độ khó một lần cho mỗi bot ngẫu nhiên.

- Đội đỏ trống trên mọi bản đồ cho phép tập tự do, mục tiêu tự hồi đầy khi bị hạ.
- Bản đồ 0–2 có một người mỗi đội dùng luật đấu đơn tối đa 120 giây. Khi hết giờ so tỉ lệ máu. Các đội hình còn lại đấu đến 5 mạng hoặc 180 giây, bằng điểm thì hòa.
- Bản đồ 3 có đủ hai phe dùng luật phá lõi, tối đa 210 giây. Phá trụ ngoài, trụ trong rồi lõi. Khi hết giờ, so máu lõi, số trụ còn lại rồi số mạng. Trụ ưu tiên lính trong bán kính 6,6 m. Đánh tướng địch khi cả hai ở trong tầm khiến trụ chuyển mục tiêu sang bạn trong 2,6 giây. Trụ ngắm 0,42 giây trước khi bắn. Mỗi phát liên tiếp cùng mục tiêu cộng 20% sát thương, tối đa 60%. Lính địch trong phạm vi 7 m làm giảm giáp công trình đang mở. Mỗi bên có thể từ 1 tới 3 tướng.

## Trao đổi trong phòng

Dùng WebSocket với JSON. Máy chủ sinh mã 6 ký tự từ ABCDEFGHJKLMNPQRSTUVWXYZ23456789, bảo đảm mã không trùng phòng đang mở. Máy chủ gắn quyền chủ phòng với phiên tạo phòng. Biết mã chỉ cho phép xin tham gia. Các ví dụ dưới đây là tin riêng biệt.

```json
{"v":2,"type":"room_create","map":1,"hero":1,"bots":[{"slot":5,"hero":0,"difficulty":2}]}
{"v":2,"type":"room_join","code":"ABC234","slot":3,"hero":2}
{"v":2,"type":"room_state","code":"ABC234","rev":2,"map":1,"slots":[{"kind":"player","hero":1,"ready":true},null,null,{"kind":"player","hero":2,"ready":false},null,{"kind":"bot","hero":0,"difficulty":2}]}
```

Sau mỗi thay đổi, server tăng rev và gửi toàn bộ room_state cho các thành viên. Client kiểm tra valid_state, đúng mã và rev mới hơn bản đã nhận. Server xác nhận riêng vị trí của mỗi người bằng room_seat.

```json
{"v":2,"type":"room_seat","code":"ABC234","slot":3}
{"v":2,"type":"room_ready","code":"ABC234","rev":2,"ready":true}
{"v":2,"type":"room_map","code":"ABC234","rev":3,"map":3}
{"v":2,"type":"room_bot","code":"ABC234","rev":4,"slot":1,"hero":4,"difficulty":1}
{"v":2,"type":"room_clear","code":"ABC234","rev":5,"slot":1}
{"v":2,"type":"room_start","code":"ABC234","rev":6}
{"v":2,"type":"room_leave","code":"ABC234"}
```

- Chỉ chủ phòng được sửa bot, xóa bot, đổi map, bắt đầu trận. Không ghi đè ô của người thật. Server từ chối ô đã có người, tướng trùng, sai mã, giá trị ngoài phạm vi hoặc rev cũ. Trả room_error kèm reason và gửi lại trạng thái cho thành viên bị lệch rev.
- Khách tự xác nhận sẵn sàng. Đổi bản đồ hoặc đội hình đặt lại trạng thái sẵn sàng của khách. Chỉ bắt đầu khi mọi khách đã sẵn sàng. Không yêu cầu hai bên bằng người. Chủ phòng rời trước trận thì đóng phòng. Khách rời thì trả ô trống.
- Server chốt đội hình, độ khó, luật và map trước khi gửi match_start. Khi có match_start, client tải bản đồ rồi gửi loaded. Server đợi toàn bộ người chơi tối đa 18 giây. Đến mốc thẻ Hỗn Loạn, người chơi có 8 giây để chọn một trong ba thẻ bằng tin pick kèm id. Trận vẫn tiếp tục. Hết giờ server chọn thẻ đầu tiên. Bot tự chọn thẻ ngẫu nhiên.

## Đồng bộ trận

Mỗi tin có v=2 và type. Trong trận gửi kèm code. Server dùng một SubViewport và World3D riêng cho từng trận, chạy logic Godot của game. Client chỉ gửi lệnh điều khiển. Server kiểm tra thời gian hồi, năng lượng, sát thương, tầm nhìn và kết quả. Luồng này độc lập với giao thức PvP cũ.

- input mang x, z, dx, dz trong khoảng -1 đến 1 cùng attack, block kiểu boolean. Ngừng di chuyển và chặn nếu sau 450 ms không có input.
- action mang slot 0 đánh thường, 1–3 kỹ năng, 4 nhảy, 5 lướt cùng dx, dz.
- snapshot khoảng 20 lần mỗi giây mang seq, units, events, hint, cards cùng năng lượng và hồi chiêu. Server lọc tướng và lính ngoài tầm nhìn theo phe. result mang outcome win, loss hoặc draw.
- Client gửi ping lúc chờ. Kết nối im lặng quá 20 giây bị dọn. Tin WebSocket dạng text tối đa 2048 byte từ client.
- Hiệu ứng online được dựng từ sự kiện kỹ năng và trạng thái đơn vị. Một số hình ảnh như đường bay đạn và hiệu ứng trụ chưa đầy đủ như trên máy.

## Kiểm tra

Khi server mặc định đang chạy, thử bằng Node 24 và hai client Godot trong hai viewport riêng.

```sh
node tools/check_server.mjs
godot --headless --script tools/check_online_room.gd -- --test-match
```

Kiểm tra phòng cục bộ

```sh
godot --headless --fixed-fps 30 --script tools/check_room.gd -- --test-match
godot -- --mobile-hud --room
```

