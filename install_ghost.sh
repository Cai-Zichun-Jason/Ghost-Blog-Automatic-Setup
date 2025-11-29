#!/bin/bash

# 定义生成文件的名称
ENV_FILE=".env"
CONFIG_YAML="config.yaml"
COMPOSE_FILE="docker-compose.yml"
NGINX_CONF="nginx.conf"
GITIGNORE=".gitignore"

echo "========================================"
echo "   Ghost 博客自动化部署向导"
echo "========================================"

# 1. 生成 .gitignore
echo ">>> 1. 初始化 .gitignore..."
cat > $GITIGNORE <<EOF
.env
config.yaml
docker-compose.yml
nginx.conf
mysql/
content/
logs/
EOF
echo "    已完成。"

# 2. 交互式问答
echo ">>> 2. 请输入配置信息："

read -p "请输入博客域名 (例如 blog.example.com): " DOMAIN
if [ -z "$DOMAIN" ]; then echo "域名不能为空"; exit 1; fi

read -p "请输入备份服务器 IP (用于防火墙白名单，如 45.192.109.37): " BACKUP_IP
if [ -z "$BACKUP_IP" ]; then BACKUP_IP="127.0.0.1"; fi

# 密码输入不回显
echo -n "请设置 MySQL Root 密码: "
read -s ROOT_PASS
echo ""
echo -n "请设置 Ghost 数据库密码: "
read -s GHOST_DB_PASS
echo ""
echo -n "请设置 备份专用账号密码: "
read -s BACKUP_PASS
echo ""

# 3. 生成 .env 和 config.yaml
echo ">>> 3. 生成配置文件..."

# 生成 config.yaml (作为元数据记录，符合你要求)
cat > $CONFIG_YAML <<EOF
app:
  domain: "$DOMAIN"
  backup_whitelist_ip: "$BACKUP_IP"
deployment:
  engine: "docker-compose"
  created_at: "$(date)"
EOF

# 生成 .env (高度简练，仅包含 Compose 运行所需变量)
cat > $ENV_FILE <<EOF
DOMAIN=$DOMAIN
MYSQL_ROOT_PASSWORD=$ROOT_PASS
GHOST_DB_PASSWORD=$GHOST_DB_PASS
BACKUP_USER_PASSWORD=$BACKUP_PASS
EOF

echo "    $ENV_FILE 和 $CONFIG_YAML 已生成。"

# 4. 生成 nginx.conf (引用变量)
# 注意：Nginx 无法直接读取 .env，我们在生成时直接写入域名
cat > $NGINX_CONF <<EOF
server {
    listen 80;
    server_name $DOMAIN;
    client_max_body_size 50m;

    location / {
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header Host \$http_host;
        proxy_pass http://ghost:2368;
    }
}
EOF
echo "    $NGINX_CONF 已生成。"

# 5. 生成 docker-compose.yml (引用 .env)
cat > $COMPOSE_FILE <<EOF
version: '3.8'

services:
  nginx:
    image: nginx:alpine
    restart: always
    ports:
      - "80:80"
    volumes:
      - ./$NGINX_CONF:/etc/nginx/conf.d/default.conf
    depends_on:
      - ghost

  ghost:
    image: ghost:5-alpine
    restart: always
    depends_on:
      - db
    env_file:
      - .env
    environment:
      url: http://\${DOMAIN}
      database__client: mysql
      database__connection__host: db
      database__connection__user: ghost
      database__connection__password: \${GHOST_DB_PASSWORD}
      database__connection__database: ghost
    volumes:
      - ./content:/var/lib/ghost/content

  db:
    image: mysql:8
    restart: always
    ports:
      - "3306:3306"
    command: --default-authentication-plugin=mysql_native_password
    env_file:
      - .env
    environment:
      MYSQL_ROOT_PASSWORD: \${MYSQL_ROOT_PASSWORD}
      MYSQL_USER: ghost
      MYSQL_PASSWORD: \${GHOST_DB_PASSWORD}
      MYSQL_DATABASE: ghost
    volumes:
      - ./mysql:/var/lib/mysql
EOF
echo "    $COMPOSE_FILE 已生成。"

# 6. 初始化数据库权限脚本 (Sidecar方式或启动后执行，这里简化为提示)
# 为了确保备份服务器能连，我们需要在数据库启动后执行 SQL
# 这里我们创建一个简单的初始化脚本，稍后手动或自动执行

echo ">>> 4. 准备就绪。"
read -p "是否立即启动服务 (make up)? [y/N] " START_NOW

if [ "$START_NOW" = "y" ] || [ "$START_NOW" = "Y" ]; then
    make up
    
    echo ">>> 正在等待数据库初始化以配置备份权限 (15秒)..."
    sleep 15
    
    echo ">>> 配置数据库备份权限..."
    # 动态执行 SQL 授权
    docker compose exec db mysql -u root -p$ROOT_PASS -e "
    CREATE USER IF NOT EXISTS 'backup_user'@'%' IDENTIFIED BY '$BACKUP_PASS';
    GRANT SELECT, SHOW VIEW, RELOAD, REPLICATION CLIENT, EVENT, TRIGGER, LOCK TABLES ON *.* TO 'backup_user'@'%';
    FLUSH PRIVILEGES;"
    
    echo ">>> ✅ 部署完成！"
else
    echo ">>> 生成完毕。请随时运行 'make up' 启动服务。"
fi