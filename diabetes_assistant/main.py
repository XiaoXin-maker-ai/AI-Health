""" FastAPI 应用入口文件 """
import os
from pathlib import Path

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from app.routers import main_router
from app.database import register_db
import uvicorn
from app.core.knowledge_base import init_knowledge_base
from contextlib import asynccontextmanager


@asynccontextmanager
async def lifespan(app: FastAPI):
    """
    应用生命周期管理：启动时初始化医学知识库
    """
    init_knowledge_base()
    yield

# 创建FastAPI实例
app = FastAPI(lifespan=lifespan)

# 添加CORS中间件
app.add_middleware(
    CORSMiddleware,
    # 允许跨域的前端地址
    allow_origins=["*"],
    # 允许携带Cookie
    allow_credentials=True,
    # 允许的请求方法
    allow_methods=["*"],
    # 允许的请求头
    allow_headers=["*"],
)

# 注册路由
app.include_router(main_router)
# 注册数据库
register_db(app)

# ---------------- 前端静态资源托管（单端口部署用） ----------------
# 默认找 frontend/dist，可用环境变量 FRONTEND_DIST 覆盖
BASE_DIR = Path(__file__).resolve().parent
DIST_DIR = Path(os.getenv("FRONTEND_DIST", BASE_DIR.parent / "frontend" / "dist")).resolve()

if DIST_DIR.exists():
    @app.get("/{full_path:path}", include_in_schema=False)
    async def serve_spa(full_path: str):
        # /api 下没匹配到的请求保持 404 JSON，不要被前端页面吞掉
        if full_path.startswith("api"):
            raise HTTPException(status_code=404, detail="Not Found")
        target = (DIST_DIR / full_path).resolve()
        # 已构建出的真实文件（js/css/图片/favicon）直接返回
        if full_path and target.is_file() and DIST_DIR in target.parents:
            return FileResponse(target)
        # 其余路径全部回 index.html，交给 vue-router 处理刷新
        return FileResponse(DIST_DIR / "index.html")
else:
    print(f"[warn] 未找到前端构建产物：{DIST_DIR}，仅提供 /api 接口。"
          f"请先执行 npx vite build")

if __name__ == "__main__":
    uvicorn.run("main:app", host="0.0.0.0", port=8000, reload=False)
