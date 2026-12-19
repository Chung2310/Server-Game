# CI/CD cho Pixel VFX Server

Xem [các lần chạy trên GitHub Actions](https://github.com/Chung2310/Server-Game/actions/workflows/cd.yml). Workflow [cd.yml](.github/workflows/cd.yml) chạy khi có push hoặc pull request vào `develop` và `production`. Để chạy thủ công, chọn **Actions → CI/CD Pipeline → Run workflow** rồi chọn nhánh.

| Sự kiện | Kiểm tra | Phát hành |
| --- | --- | --- |
| Pull request | Build image và kiểm thử | Không đẩy image hoặc truy cập VPS |
| Push hoặc chạy thủ công trên `develop` | Build image và kiểm thử | GHCR và staging |
| Push hoặc chạy thủ công trên `production` | Build image và kiểm thử | GHCR và production |

## 1. Build và kiểm thử

Job `ci` build [Dockerfile](Dockerfile) với Node.js 24 và Godot 4.8 cho Linux amd64. Runner khởi động MongoDB 8 tạm trên cổng 27017 rồi chạy [tools/ci.sh](tools/ci.sh) bên trong image. Bài kiểm thử bao gồm cấu hình, admin, mô phỏng chiến đấu, tài khoản, tiến trình và trận đấu WebSocket. Hai bài kiểm thử tài khoản và tiến trình dùng cổng 24581.

Để chạy lại trên Linux có Docker và MongoDB thử nghiệm riêng tại 127.0.0.1:27017, chạy từ thư mục chứa `project.godot`. Không dùng database thật. Bài kiểm tra admin tạo và xóa database ngẫu nhiên trên MongoDB local.

```bash
docker build -t arena:ci .
docker run --rm --network host -v "$PWD/tools:/app/tools:ro" \
  -e MONGODB_URI=mongodb://127.0.0.1:27017/spellbound_ci arena:ci bash tools/ci.sh
```

## 2. Phát hành image

Sau khi kiểm thử thành công, job `ci` dùng `GITHUB_TOKEN` đẩy chính image đã kiểm thử lên `ghcr.io/chung2310/server-game` với tag nhánh và `sha-<commit>`. Job `deploy` nhận digest qua `SERVER_IMAGE`. Các lần triển khai cùng nhánh được chạy lần lượt.


## 3. Triển khai lên VPS

Tạo secrets trong GitHub Actions theo quy ước ERP. Dùng [.env.example](.env.example) ở thư mục gốc làm mẫu cho `ENV_FILE` và `ENV_FILE_PROD`. Điền giá trị riêng của game cho từng môi trường.

| Cấu hình | Staging | Production |
| --- | --- | --- |
| Máy chủ | `SSH_HOST` | `SSH_HOST_PROD` |
| Tài khoản SSH | `SSH_USER` | `SSH_USER_PROD` |
| Khóa riêng | `SSH_KEY` | `SSH_KEY_PROD` |
| Cổng SSH, mặc định 22 | `SSH_PORT` | `SSH_PORT_PROD` |
| Nội dung cấu hình server | `ENV_FILE` | `ENV_FILE_PROD` |

Mỗi tệp cấu hình cần `MONGODB_URI` trỏ tới database riêng mà container truy cập được. Nếu MongoDB chạy trong container khác, dùng tên dịch vụ trên mạng Docker chung. Xem [cấu hình tài khoản](ROOMS.md) để đặt thông tin xác thực. Giữ URI trên server. Client chỉ cần `GAME_SERVER_URL` trỏ tới địa chỉ `wss://` công khai.

## 4. Kiểm tra và khôi phục

VPS cần Bash, Docker Compose v2 hỗ trợ `up --wait`, quyền truy cập Docker và mạng Docker ngoài `default_network` dùng chung với MongoDB. Mặc định mỗi môi trường dùng VPS riêng. Có thể đặt `ARENA_NETWORK` và `ARENA_PORT` trong môi trường shell của tài khoản SSH để đổi mạng và cổng host. Đặt thêm secret `SSH_KNOWN_HOSTS` hoặc `SSH_KNOWN_HOSTS_PROD` chứa dòng known_hosts đã xác minh để kiểm tra khóa máy chủ. Khi thiếu, runner chấp nhận khóa trong lần kết nối đầu của mỗi job.

[deploy.sh](tools/deploy.sh) gửi Compose, digest và `server.env` qua SSH vào `~/pixel-vfx-server/<staging|production>/<run-id>-<attempt>/`. [release.sh](tools/release.sh) kéo image và thay container. Việc này ngắt các trận đang chạy. Cấu hình TLS và reverse proxy theo [ROOMS.md](ROOMS.md#đưa-lên-vps) để truy cập cổng nội bộ `127.0.0.1:24580`.

Job chỉ thành công khi container trả lời WebSocket ping và log có `MongoDB accounts ready`. Kiểm tra này không bao gồm tên miền hoặc TLS bên ngoài. Sau khi thành công, liên kết `current` trỏ đến thư mục bản vừa triển khai. Nếu bản mới lỗi khi khởi động và đã có `current`, script thử khôi phục bản trước trên VPS và vẫn báo job lỗi.

Để khôi phục thủ công staging, vào thư mục bản tốt đã lưu và chạy:

```bash
cd ~/pixel-vfx-server/staging/123456789-1
docker compose -p arena-staging up -d --wait arena
docker compose -p arena-staging logs --tail 50 arena
```

Thay tên thư mục mẫu trước khi chạy. Với production, thay `staging` bằng `production` ở cả đường dẫn và tên project Compose. Giữ kín các thư mục bản cũ vì chúng chứa cấu hình môi trường. Khôi phục image không hoàn tác dữ liệu MongoDB.
