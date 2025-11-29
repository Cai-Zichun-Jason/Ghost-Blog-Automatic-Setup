# Makefile for Ghost Blog Deployment

# 默认目标
.DEFAULT_GOAL := help

# 声明伪目标，防止与文件名冲突
.PHONY: help setup up stop restart remove logs

help:
	@echo "可用命令:"
	@echo "  make setup   - 运行交互式脚本，生成配置文件 (.env, config.yaml, docker-compose.yml)"
	@echo "  make up      - 启动服务 (基于已生成的配置)"
	@echo "  make stop    - 暂停服务 (容器停止，但保留容器实例)"
	@echo "  make restart - 重启服务"
	@echo "  make remove  - 【危险】停止并删除容器、网络，并清理所有生成的配置文件"
	@echo "  make logs    - 查看服务日志"

setup:
	@chmod +x install_ghost.sh
	@./install_ghost.sh

up:
	@if [ ! -f docker-compose.yml ]; then echo "错误: 配置文件未找到，请先运行 'make setup'"; exit 1; fi
	@echo ">>> 正在启动服务..."
	@docker compose up -d
	@echo ">>> 服务已在后台运行"

stop:
	@echo ">>> 正在暂停服务..."
	@docker compose stop
	@echo ">>> 服务已暂停"

restart:
	@docker compose restart

remove:
	@echo ">>> ⚠️  警告: 即将删除所有容器和生成的配置文件！(数据卷 volumes 默认保留)"
	@read -p "确认执行? [y/N] " confirm; \
	if [ "$$confirm" = "y" ]; then \
		docker compose down; \
		rm -f .env config.yaml docker-compose.yml nginx.conf .gitignore; \
		echo ">>> 清理完毕 (保留了 ./content 和 ./mysql 数据目录)"; \
	else \
		echo ">>> 操作取消"; \
	fi

logs:
	@docker compose logs -f