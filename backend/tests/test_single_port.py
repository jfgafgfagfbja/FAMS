"""Bo dieu phoi single_port.py: web tinh va API tren cung mot cong (ban chay cong khai)."""
import asyncio
import importlib
import sys

import pytest
from fastapi.testclient import TestClient


@pytest.fixture()
def single_port(tmp_path, monkeypatch):
    web = tmp_path / "web"
    (web / "assets").mkdir(parents=True)
    (web / "index.html").write_text("<!doctype html><title>FAMS</title>", encoding="utf-8")
    (web / "main.dart.js").write_text("console.log('fams')", encoding="utf-8")
    (web / "assets" / "logo.png").write_bytes(b"\x89PNG\r\n\x1a\n")
    (web / "assets" / "fonts").mkdir()
    (web / "assets" / "fonts" / "MaterialIcons-Regular.otf").write_bytes(b"OTTO-font-gia")
    # WEB_DIR doc luc import nen phai import lai module sau khi dat bien moi truong.
    monkeypatch.setenv("WEB_DIR", str(web))
    sys.modules.pop("single_port", None)
    module = importlib.import_module("single_port")
    yield module
    sys.modules.pop("single_port", None)


@pytest.fixture()
def web_client(single_port):
    # raise_server_exceptions=False: loi trong app thanh 500 nhu uvicorn tra cho trinh
    # duyet, thay vi bung ngoai le trong test.
    return TestClient(single_port.app, raise_server_exceptions=False)


def test_tep_co_that_tra_200(web_client):
    res = web_client.get("/assets/logo.png")
    assert res.status_code == 200
    assert res.content == b"\x89PNG\r\n\x1a\n"
    # Moi tep cua ban build deu phai hoi lai may chu (ten tep khong gan ma bam).
    assert res.headers["cache-control"] == "no-cache"


def test_lan_dau_mo_trang_xoa_bo_nho_dem_mot_lan(web_client):
    """Ban luu truoc khi co no-cache (font sua tu 05/11) trinh duyet coi la con moi vai ngay:
    lan dau mo trang may chu bao xoa bo nho dem, kem cookie de khong xoa lai moi lan."""
    first = web_client.get("/", headers={"If-None-Match": '"etag-cu"'})
    assert first.status_code == 200  # khong 304: phai tra day du de trinh duyet doc header
    assert first.headers["clear-site-data"] == '"cache"'
    assert "fams_cache=" in first.headers["set-cookie"]

    # TestClient giu cookie nhu trinh duyet: lan sau khong xoa nua, 304 binh thuong.
    again = web_client.get("/", headers={"If-None-Match": first.headers["etag"]})
    assert again.status_code == 304
    assert "clear-site-data" not in again.headers

    # Chi trang chinh mang header nay, tep khac (font, js) khong.
    assert "clear-site-data" not in web_client.get("/main.dart.js").headers


def test_font_bieu_tuong_cung_phai_hoi_lai_may_chu(web_client):
    """Font MaterialIcons bi tree-shake doi noi dung moi lan build ma giu ten tep: trinh duyet
    giu font cu thi bieu tuong moi hien o trong (nut "Mở rộng", nut may anh ngay 05/12/2026)."""
    res = web_client.get("/assets/fonts/MaterialIcons-Regular.otf")
    assert res.status_code == 200
    assert res.headers["cache-control"] == "no-cache"
    # Tep chua doi: trinh duyet hoi lai thi nhan 304, khong tai lai ca tep.
    again = web_client.get("/assets/fonts/MaterialIcons-Regular.otf", headers={"If-None-Match": res.headers["etag"]})
    assert again.status_code == 304


def test_tep_js_va_trang_goc_luon_hoi_lai_may_chu(web_client):
    res = web_client.get("/main.dart.js")
    assert res.status_code == 200
    assert res.headers["cache-control"] == "no-cache"

    res = web_client.get("/")
    assert res.status_code == 200
    assert "<title>FAMS</title>" in res.text
    assert res.headers["cache-control"] == "no-cache"


@pytest.mark.parametrize("path", ["/khong-co-file-nay.png", "/khong-co.js", "/thu-muc/khong-co/"])
def test_tep_khong_co_tra_404_chu_khong_500(web_client, path):
    res = web_client.get(path)
    assert res.status_code == 404
    # Khong roi ve index.html: app dinh tuyen bang dau #, tep thieu phai hien la loi.
    assert "<title>FAMS</title>" not in res.text


def test_sai_phuong_thuc_voi_tep_tinh_tra_405(web_client):
    assert web_client.post("/index.html").status_code == 405


def test_api_van_di_qua_backend(web_client):
    res = web_client.get("/api/")
    assert res.status_code == 200
    assert res.json() == {"app": "FAMS", "status": "ok"}
    assert "cache-control" not in res.headers


def test_su_kien_lifespan_chuyen_cho_backend(single_port, monkeypatch):
    seen = []

    async def fake_api(scope, receive, send):
        seen.append(scope["type"])

    monkeypatch.setattr(single_port, "api", fake_api)
    asyncio.run(single_port.app({"type": "lifespan"}, None, None))
    assert seen == ["lifespan"]
