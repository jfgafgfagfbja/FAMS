#!/bin/bash
# Bat CSDL tren may chu va nap ban sao du lieu cong khai (chi chay mot lan, tren CSDL trong).
set -e
cd /opt/fams
sudo docker compose up -d db 2>&1 | tail -1
for i in $(seq 1 40); do
  s=$(sudo docker inspect -f '{{.State.Health.Status}}' fams-db-1 2>/dev/null || true)
  [ "$s" = healthy ] && break
  sleep 3
done
echo "db=$s"
co_bang=$(sudo docker compose exec -T db psql -U fams -d fams_public -tAc "select count(*) from information_schema.tables where table_name='students'")
if [ "$co_bang" = "0" ]; then
  sudo docker compose exec -T db pg_restore -U fams -d fams_public --no-owner --no-acl /backup/fams_public.dump
  echo "nap-xong"
else
  echo "CSDL da co du lieu - bo qua buoc nap"
fi
sudo docker compose exec -T db psql -U fams -d fams_public -tAc "select 'sinh vien='||(select count(*) from students)||' vector='||(select count(*) from face_embeddings)||' phien='||(select count(*) from attendance_sessions)||' ban ghi='||(select count(*) from attendance_records)||' alembic='||(select version_num from alembic_version)"
