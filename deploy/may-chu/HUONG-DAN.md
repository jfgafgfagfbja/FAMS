# Chạy FAMS trên máy chủ Linux 24/7

Kết quả: link cố định `https://<tên-máy>.<tailnet>.ts.net` sống cả khi máy cá nhân tắt.
Ra Internet qua **Tailscale Funnel** nên không cần tên miền, không cần mở cổng 80/443 —
Tailscale tự lo chứng chỉ HTTPS (trình duyệt chỉ cho dùng camera trên HTTPS).

Cách chạy giống bản công khai trên máy Windows ([../tailscale](../tailscale)): một cổng 7860
phục vụ cả giao diện web đã build sẵn lẫn API (`backend/single_port.py`), chỉ nghe trên
`127.0.0.1`.

## Máy cần gì

| Mục | Yêu cầu |
| --- | --- |
| Hệ điều hành | Ubuntu x86_64 (đã chạy trên 26.04) |
| CPU / RAM | 2 vCPU, từ 2 GB RAM. Script tạo thêm 4 GB swap |
| Ổ cứng | từ 30 GB |
| Mạng | chỉ cần mở cổng SSH 22 để cài đặt |

RAM đo thật: backend chiếm khoảng 700 MB khi chạy, đỉnh khoảng 1,3 GB lúc nạp mô hình nhận
diện. Trên AWS, máy `t3.small` (2 vCPU, 2 GB) đủ dùng.

## Dựng lần đầu

Các lệnh dưới chạy trên máy Windows có mã nguồn, thay `IP` và đường dẫn khóa SSH.

**1. Cài swap, Docker, Tailscale và lấy mã nguồn về `/opt/fams/src`:**

```bash
scp -i khoa.pem deploy/may-chu/cai-may-chu.sh ubuntu@IP:/tmp/
ssh -i khoa.pem ubuntu@IP "bash /tmp/cai-may-chu.sh"
```

**2. Chép lên máy chủ** (vào `/opt/fams`):

| Chép gì | Vào đâu | Lấy ở đâu |
| --- | --- | --- |
| `deploy/may-chu/docker-compose.yml` | `/opt/fams/docker-compose.yml` | repo |
| Bản web Flutter đã build | `/opt/fams/web/` | `flutter build web --release --dart-define=API_BASE_URL=/api` trong `mobile/` |
| Ảnh bằng chứng | `/opt/fams/evidence/` | thư mục dữ liệu bản công khai |
| `2.7_80x80_MiniFASNetV2.onnx` | `/opt/fams/models/` | `backend/models/` (không có trong git) |

**3. Tạo `/opt/fams/.env`** (quyền 600, không commit):

```
SECRET_KEY=<openssl rand -hex 32>
APP_PUBLIC_URL=https://fams.<tailnet>.ts.net
POSTGRES_PASSWORD=<openssl rand -hex 24>
```

Muốn gửi email cho phụ huynh thì tạo thêm `/opt/fams/email.env` với `SMTP_HOST`,
`SMTP_PORT`, `SMTP_USER`, `SMTP_PASSWORD`, `MAIL_FROM`. Không có tệp này thì vẫn có thông báo
trong ứng dụng.

**4. Nạp dữ liệu.** Xuất CSDL ở máy cũ rồi đặt vào `/opt/fams/backup/fams_public.dump`:

```bash
docker exec fams-db-1 pg_dump -U fams -d fams_public -Fc --no-owner --no-acl -f /tmp/fams_public.dump
docker cp fams-db-1:/tmp/fams_public.dump .
```

Sau đó trên máy chủ: `bash /opt/fams/src/deploy/may-chu/nap-du-lieu.sh`. Script chỉ nạp khi
CSDL còn trống, chạy lại không hỏng gì.

**5. Chạy FAMS:**

```bash
cd /opt/fams && sudo docker compose up -d --build
```

Lần đầu build mất vài phút, lần đầu khởi động tải thêm mô hình nhận diện khoảng 300 MB.

**6. Mở ra Internet:**

```bash
sudo tailscale up --hostname=fams
sudo tailscale funnel --bg 7860
```

Lệnh đầu in ra một link đăng nhập — mở link, đăng nhập Tailscale, bấm Connect. Tên `fams`
phải chưa có máy nào khác dùng, nếu không máy chủ sẽ thành `fams-1`; đổi tên ở
https://login.tailscale.com/admin/machines.

Cả Docker (`restart: unless-stopped`) lẫn Funnel (`--bg`) đều tự chạy lại khi máy chủ khởi
động lại.

## Cập nhật code

```bash
cd /opt/fams/src && git pull
cd /opt/fams && sudo docker compose up -d --build backend
```

Giao diện web không build trên máy chủ (máy nhỏ, build Flutter rất nặng): build ở máy có
Flutter rồi chép đè vào `/opt/fams/web/`, không cần khởi động lại.

## Sao lưu dữ liệu

```bash
cd /opt/fams && sudo docker compose exec -T db pg_dump -U fams -d fams_public -Fc -f /backup/fams_$(date +%F).dump
```

Tệp nằm ở `/opt/fams/backup/`, tải về bằng `scp`.
