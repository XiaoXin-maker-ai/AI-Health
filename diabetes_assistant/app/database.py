"""注册 Tortoise ORM 生命周期"""
import os

from tortoise.contrib.fastapi import register_tortoise
from app.config import TORTOISE_ORM

# 注册数据库
def register_db(app):
    # 注册 Tortoise ORM 到 FastAPI 应用
    # app：FastAPI 应用实例
    # config：Tortoise ORM 配置
    # generate_schemas：是否自动创建表结构，由 .env 的 DB_AUTO_SCHEMA 控制
    auto_schema = os.getenv("DB_AUTO_SCHEMA", "false").lower() in ("1", "true", "yes")
    register_tortoise(
        app,
        config=TORTOISE_ORM,
        generate_schemas=auto_schema
    )