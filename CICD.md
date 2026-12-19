# CI/CD cho Pixel VFX Server

Tài liệu này đề xuất cách áp dụng workflow `.github/workflows/cd.yml` của `Igen-ERP-chuẩn` cho Spellbound Arena Server. Dự án hiện chưa có workflow GitHub Actions, Dockerfile hay tệp Compose. Có thể chạy phần kiểm thử ngay khi đã cài đủ công cụ. Phần triển khai mô tả cấu hình cần bổ sung.

## Khi nào triển khai?

| Sự kiện | Kiểm tra | Phát hành |
| --- | --- | --- |
| Pull request vào `develop` hoặc `production` | Chạy CI, build thử image | Không đẩy image hoặc truy cập VPS |
| Push hoặc merge vào `develop` | Chạy CI | Đẩy image lên GHCR, triển khai staging |
| Push hoặc merge vào `production` | Chạy CI | Đẩy image lên GHCR, triển khai production |

Giữ ba job nối tiếp của ERP là `ci-checks` → `build-image` → `deploy`. Nếu một job lỗi, dừng các job sau. Nhóm các lượt chạy theo workflow và Git ref. Chỉ hủy lượt chạy cũ của pull request để tránh ngắt một lần triển khai đang diễn ra.

## 1. Kiểm thử trên runner Linux

Chạy từ thư mục chứa `project.godot`. Cài Godot 4.8 và Node.js 24 vào `PATH`. Khởi động MongoDB tạm cho riêng job và chờ MongoDB nhận kết nối trên cổng 27017. Không cấp secrets của VPS cho job này.

Đoạn Bash dưới đây chạy trong một bước để server và các bài kiểm thử cùng dùng một database. Hai bài kiểm thử tài khoản và tiến trình dùng cố định cổng 24581. Cờ `--test-match` chọn collection `players_test`.

```bash
set -euo pipefail
export MONGODB_URI=mongodb://127.0.0.1:27017/spellbound_ci
npm ci --prefix server/db
node server/db/check_config.mjs
node server/db/check_admin.mjs
godot --headless --fixed-fps 60 --script tools/check_simulation.gd

log=$(mktemp)
godot --headless --script server/main.gd -- \
  --bind=127.0.0.1 --port=24581 --test-match >"$log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" || true' EXIT
ready() {
  grep -qF 'ROOM SERVER READY' "$log" &&
  grep -qF 'MongoDB accounts ready' "$log"
}
for attempt in {1..60}; do
  ready && break
  kill -0 "$pid" 2>/dev/null || break
  sleep 1
done
if ! ready; then
  cat "$log"
  exit 1
fi
node tools/check_accounts.mjs
node tools/check_progress.mjs
node tools/check_server.mjs ws://127.0.0.1:24581
```

Chỉ cho qua CI khi tất cả lệnh thành công. Nếu chỉ thấy `ROOM SERVER READY`, kiểm tra tiến trình Node, driver MongoDB và URI. Server có thể mở cổng trước khi dịch vụ tài khoản sẵn sàng. Khi thay đổi giao thức hoặc luật chơi, kiểm tra thêm với client theo [ROOMS.md](ROOMS.md).

## 2. Đóng gói và đẩy image lên GHCR

- Tạo `Dockerfile` với Godot 4.8 và Node.js 24. Chép `server/db/package*.json` trước, chạy `npm ci --omit=dev --prefix server/db`, rồi chép `project.godot`, `scripts/` và `server/`. Chạy bằng người dùng không có quyền root. Server không cần import tài nguyên đồ họa.
- Thêm `**/.env`, `**/node_modules`, `.godot` và `.git` vào `.dockerignore`. Không đưa thông tin đăng nhập vào image.
- Dùng Docker Buildx. Với push, cấp `contents: read` và `packages: write` cho job build, đăng nhập `ghcr.io` bằng `github.actor` và `GITHUB_TOKEN`. Gắn tag theo nhánh và commit như ERP. Dùng tên repository viết thường.
- Truyền tham chiếu đầy đủ `ghcr.io/<owner>/<repo>@sha256:<digest>` từ kết quả build sang job deploy qua biến `SERVER_IMAGE`. Dùng digest để triển khai đúng bản đã kiểm tra kể cả khi tag nhánh vừa thay đổi.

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

Mẫu `docker-compose.yml` dưới đây giả định mỗi môi trường có VPS riêng, reverse proxy chạy trên host và Dockerfile dùng lệnh mặc định có thể ghi đè bằng `command`.

```yaml
services:
  arena:
    image: ${SERVER_IMAGE:?missing SERVER_IMAGE}
    env_file: ./server.env
    command: ["godot", "--headless", "--script", "server/main.gd", "--", "--bind=0.0.0.0", "--port=24580"]
    ports:
      - "127.0.0.1:24580:24580"
    restart: unless-stopped
```

Godot nghe trên mọi giao diện trong container để nhận kết nối qua Docker. Trên VPS, chỉ reverse proxy ở loopback cần truy cập cổng 24580. Cấu hình TLS và WebSocket theo [hướng dẫn VPS](ROOMS.md#đưa-lên-vps). Nếu dùng chung VPS, tách thư mục, tên project Compose, cổng host và đích proxy.

1. Chọn secrets theo nhánh. Chép Compose vào thư mục triển khai, ví dụ `/opt/pixel-vfx-server/staging` hoặc `/opt/pixel-vfx-server/production`. Lưu digest, Compose và cấu hình của bản đang chạy để có thể khôi phục. Bảo vệ bản sao cấu hình như tệp gốc.
2. Ghi nội dung secret môi trường vào `server.env` với quyền `600`. Truyền `SERVER_IMAGE` vào phiên SSH. Với image riêng tư, đăng nhập GHCR trên VPS bằng token có quyền đọc package qua `--password-stdin`.
3. Chạy các lệnh sau trong thư mục triển khai. Thay container sẽ ngắt các trận đang chạy trong bộ nhớ. Chọn thời điểm không có trận trước khi chạy `up`.

```bash
set -euo pipefail
docker compose config --quiet
docker compose pull arena
docker compose up -d --pull never arena
docker compose ps arena
docker compose logs --since 2m arena
```

## Xác nhận và khôi phục

Trong 60 giây, kiểm tra log **của container mới** có cả hai dòng sẵn sàng như bước CI. Từ runner, mở WebSocket tới tên miền của môi trường vừa triển khai, gửi `{"v":2,"type":"ping"}` và yêu cầu phản hồi `{"v":2,"type":"pong"}` trong 10 giây. Kiểm tra cả hai điều kiện vì ping vẫn có thể thành công khi MongoDB lỗi. Không chạy bộ kiểm thử tạo tài khoản trên production.

Nếu kiểm tra thất bại sau khi thay container, đánh dấu deploy lỗi, lưu log đã che thông tin nhạy cảm và khôi phục Compose cùng `server.env` của lần triển khai tốt gần nhất. Đặt lại `SERVER_IMAGE` bằng digest đã lưu, chạy lại `pull`, `up` và hai kiểm tra trên. Khôi phục image không hoàn tác dữ liệu MongoDB hoặc phục hồi trận đã ngắt.
