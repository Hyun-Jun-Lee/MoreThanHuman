from hashlib import sha256
from pathlib import Path

from fastapi import APIRouter, Depends, Request
from fastapi.responses import HTMLResponse, RedirectResponse
from fastapi.templating import Jinja2Templates
from sqlalchemy.orm import Session

from database import get_db
from domains.admin.access import AdminAccessService, cookie_name

router = APIRouter(tags=["admin-web"])
templates = Jinja2Templates(directory=str(Path(__file__).parent / "templates"))


def _page(request: Request, name: str) -> HTMLResponse:
    static = Path(__file__).parent / "static"
    assets = {
        filename: f"/admin/assets/{filename}?v={sha256((static / filename).read_bytes()).hexdigest()[:16]}"
        for filename in ("admin.css", "admin.js")
    }
    response = templates.TemplateResponse(name, {"request": request, "assets": assets})
    response.headers["Cache-Control"] = "no-store"
    return response


@router.get("/admin/login", response_class=HTMLResponse)
def login_page(request: Request):
    return _page(request, "login.html")


@router.get("/admin/users", response_class=HTMLResponse)
def users_page(request: Request, db: Session = Depends(get_db)):
    session = AdminAccessService(db).session(request.cookies.get(cookie_name()))
    if session is None:
        return RedirectResponse("/admin/login", status_code=303)
    return _page(request, "dashboard.html")


@router.get("/admin", response_class=HTMLResponse)
@router.get("/admin/analytics", response_class=HTMLResponse)
def analytics_page(request: Request, db: Session = Depends(get_db)):
    if AdminAccessService(db).session(request.cookies.get(cookie_name())) is None:
        return RedirectResponse("/admin/login", status_code=303)
    return _page(request, "analytics.html")


@router.get("/admin/topics", response_class=HTMLResponse)
def topics_page(request: Request, db: Session = Depends(get_db)):
    if AdminAccessService(db).session(request.cookies.get(cookie_name())) is None:
        return RedirectResponse("/admin/login", status_code=303)
    return _page(request, "topics.html")


@router.get("/admin/snacks", response_class=HTMLResponse)
def snacks_page(request: Request, db: Session = Depends(get_db)):
    if AdminAccessService(db).session(request.cookies.get(cookie_name())) is None:
        return RedirectResponse("/admin/login", status_code=303)
    return _page(request, "snacks.html")


@router.get("/admin/users/{user_id}/purchases", response_class=HTMLResponse)
def purchases_page(user_id: str, request: Request, db: Session = Depends(get_db)):
    if AdminAccessService(db).session(request.cookies.get(cookie_name())) is None:
        return RedirectResponse("/admin/login", status_code=303)
    return _page(request, "purchases.html")
