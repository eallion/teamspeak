# TeamSpeak 3 语音服务器

单个容器同时提供 TeamSpeak 3 语音服务与面向普通用户的连接说明页。语音走 `9987/udp`；说明页是纯静态 HTML/CSS/JS，由容器内 busybox httpd 在 `8080` 提供，宿主机用 Caddy 或 nginx 反代并终结 HTTPS。

页面会自动使用浏览器当前访问的域名作为语音服务器地址，所以只要 Web 域名和语音域名相同，不需要额外配置；域名不同时用 `TS3_HOST` 覆盖。

![浅色模式](assets/screenshot.png)

## 快速开始

```bash
docker compose pull
docker compose up -d
```

首次启动后，按下面「管理员」一节获取权限密钥和 ServerQuery 密码。

数据保存在宿主机 `./data`（容器内 `/var/ts3server`）。删除 `./data` 会丢失服务器配置、频道、权限和上传文件，同时下次启动会重新生成管理员密钥和密码。

## 管理员

### 成为服务器管理员（TS3 客户端）

首次启动时，TS3 会在日志里生成一个一次性的 ServerAdmin 权限密钥：

```bash
docker compose logs ts3 | grep -E 'token=|password=|apikey='
```

找到 `token=xxxxxxxx`，复制等号后面的那串（不要带 `token=`），然后：

1. 用 TeamSpeak 3 客户端连上服务器（地址和端口就是网页上显示的，例如 `ts3.example.com:9987`），随便起个昵称进入。
2. 客户端菜单：**权限 → 使用密钥**（Permissions → Use Privilege Key）。
3. 粘贴 token，确定。你的客户端身份会加入 **Server Admin** 组，立即成为管理员；没生效就重连一次。

`token` 是一次性的，用过就失效。成为管理员后，可以在客户端里继续管理频道、权限，或者给其他成员分配权限。

### ServerQuery 管理员

日志里还会打印：

```text
loginname= "serveradmin", password= "..."
apikey= "..."
```

这是 **ServerQuery** 账号，用于 YaTQA、机器人、`nc 127.0.0.1 10011` 等管理工具，不是 TS3 客户端的连接密码。只在首次创建数据库时显示一次，请保存好；也可以在 `.env` 里设置 `TS3_ADMIN_PASSWORD` 固定密码。

### 重新生成权限密钥 / 重置密码

- 权限密钥丢了或已经用过：用 `serveradmin` 登录 ServerQuery（或 YaTQA），执行：
  ```text
  login serveradmin <密码>
  use sid=1
  tokenadd tokentype=0 tokenid1=6 tokenid2=0
  ```
  返回的 `token=` 就是新的 ServerAdmin 密钥（`tokenid1=6` 是 Server Admin 组）。
- 忘记 `serveradmin` 密码：在 `.env` 里设置 `TS3_ADMIN_PASSWORD=新密码`，然后 `docker compose up -d`，容器启动时会把密码设为该值。
- 如果连 `./data` 也删了，下次启动会重新初始化并生成新的 token 和密码，但所有服务器配置、频道、权限和上传文件都会丢失。

### 网页名称和 TS3 客户端名称

网页上的服务器名称来自 `TS3_NAME` 环境变量，和你在 TS3 客户端里改的服务器名（`virtualserver_name`）是两套。要改网页显示的名字，改 `.env` 里的 `TS3_NAME` 后重启容器。

## 端口

| 端口 | 协议 | 是否 TS3 默认 | 公网开放 | 说明 |
| --- | --- | --- | --- | --- |
| `9987` | UDP | 是 | **是** | 语音端口，`TS3_PORT` 可改；同时决定容器监听端口与 compose 宿主映射 |
| `30033` | TCP | 是 | **是** | 文件传输端口（头像、频道图标、上传文件），`TS3_FILE_PORT` 可改 |
| `10011` | TCP | 是 | 否 | ServerQuery（raw），默认只绑定宿主机 `127.0.0.1` |
| `10022` | TCP | 是 | 否 | ServerQuery（SSH），默认只绑定宿主机 `127.0.0.1` |
| `10080` | TCP | 是（已关闭） | 否 | WebQuery，容器内用 `query_protocols=raw,ssh` 关闭 |
| `9988` | TCP | 否（项目添加） | 否 | Web 说明页宿主机映射，容器内监听 `8080`，`TS3_WEB_PORT` 可改 |
| `443` | TCP | 否（反代） | **是** | Caddy/nginx HTTPS |
| `80` | TCP | 否（反代） | 可选 | Let's Encrypt 证书申请和 HTTP→HTTPS 跳转 |

### 公网开放建议

- **必须放行**：`9987/udp`、`30033/tcp`，以及反代用的 `443/tcp`（`80/tcp` 可选）。
- **不要对公网开放**：`10011/tcp`、`10022/tcp`、`9988/tcp`、`10080/tcp`。
- 普通语音客户端只需要 `9987/udp` 和 `30033/tcp`，不需要 `10011`。`10011` 只给 YaTQA、ts3admin、机器人等 ServerQuery 工具用；远程管理建议走 SSH 隧道或 VPN：
  ```bash
  ssh -L 10011:127.0.0.1:10011 user@你的服务器
  ```
  然后 YaTQA 连 `127.0.0.1:10011`。确实要公网开放 ServerQuery 时，优先开放加密的 `10022/tcp` 而不是 raw 的 `10011/tcp`，并设置强 `TS3_ADMIN_PASSWORD`。
- `9988/tcp` 只给反代或本机调试用。如果 Caddy/nginx 和 TS3 在同一个 Docker 网络，反代直接用 `ts3:8080`，不需要经过 `9988`；可以把 compose 里的映射改成 `"127.0.0.1:${TS3_WEB_PORT:-9988}:8080"`，或者直接删掉这行端口映射。
- Docker 发布的端口会绕过部分宿主机 UFW 规则，所以 `9988` 最好直接在 compose 里绑定到 `127.0.0.1`，不要只依赖防火墙；云服务器还要在安全组里只放行上面「必须放行」的端口。
- 如果宿主机 `9988` 已被占用，在 `.env` 里改 `TS3_WEB_PORT`。

## 环境变量

| 变量 | 默认 | 说明 |
| --- | --- | --- |
| `TS3_HOST` | 空 | 页面显示的语音服务器域名/IP。留空时自动使用浏览器当前访问的域名（即反代域名）；只填主机名，不要带端口。Web 域名与语音域名不同时设置。 |
| `TS3_PORT` | `9987` | 语音 UDP 端口，同时决定容器内监听端口与 compose 宿主映射。 |
| `TS3_FILE_PORT` | `30033` | 文件传输 TCP 端口，同时决定容器内监听端口与 compose 宿主映射。 |
| `TS3_NAME` | `Teamspeak Server` | 页面标题与服务器名称。 |
| `TS3_NOTICE` | `五湖四海，开一局！` | 页面公告；留空不显示。 |
| `TS3_ADMIN_PASSWORD` | 空 | ServerQuery 管理员 `serveradmin` 的密码。设置后每次启动都会把密码设为该值，可用于重置忘记的密码；留空则首次启动随机生成并打印在日志里。 |
| `TS3_WEB_PORT` | `9988` | compose 映射到宿主机的 Web 端口；容器内固定监听 `8080`。 |

用 compose 部署时，把变量写在项目目录的 `.env` 里（可从 `.env.example` 复制）：

```dotenv
TS3_HOST=voice.example.com
TS3_PORT=9987
TS3_FILE_PORT=30033
TS3_WEB_PORT=9988
TS3_NAME="Teamspeak Server"
TS3_NOTICE="五湖四海，开一局！"
TS3_ADMIN_PASSWORD=change-me
```

- `TS3_NAME` 和 `TS3_NOTICE` 可以包含中文、引号、`<`、`&` 等字符；入口脚本会做 JSON 转义，页面用 `textContent` 写入，不会当作 HTML 执行。
- `TS3_PORT`、`TS3_FILE_PORT` 必须是 `1-65535` 的数字，否则容器会直接退出并打印错误。
- 值里有空格或 `#` 时，在 `.env` 里用双引号包起来，例如 `TS3_NAME="周末 开黑基地"`。
- `TS3_ADMIN_PASSWORD` 会以环境变量形式保存在 compose 配置里，请使用强密码并保护好 `.env`。

直接用 `docker run`：

```bash
docker run -d --name teamspeak \
  -e TS3_HOST=voice.example.com \
  -e TS3_NAME=周末开黑基地 \
  -e TS3_NOTICE="周五晚 8 点开黑" \
  -p 9987:9987/udp -p 30033:30033/tcp \
  -p 127.0.0.1:10011:10011/tcp -p 127.0.0.1:10022:10022/tcp \
  -p 9988:8080/tcp \
  -v "$PWD/data:/var/ts3server" \
  eallion/teamspeak:latest
```

## 反向代理

Web 页面是纯静态文件，不需要 WebSocket 或特殊请求头。反代只需要把 HTTPS 请求转发到宿主机 `9988`（或同一 Docker 网络里的 `ts3:8080`）。

- Caddy/nginx 和 TS3 在**同一个 Docker 网络**：用 `ts3:8080`（服务名 `ts3`，容器端口 `8080`），不要用 `9988`。
- Caddy/nginx 在**宿主机**上：用 `127.0.0.1:9988`。
- `9988` 是宿主机映射端口；Caddy 容器里访问 `127.0.0.1:9988` 访问的是 Caddy 自己，不是 TS3。

### Caddy

宿主机安装的 Caddy：

```caddyfile
ts3.example.com {
    reverse_proxy 127.0.0.1:9988
    header /config.js Cache-Control "no-store"
}
```

Caddy 和 TS3 在同一个 compose 网络里：

```caddyfile
ts3.example.com {
    reverse_proxy ts3:8080
    header /config.js Cache-Control "no-store"
}
```

如果 Caddy 在另一个 compose 项目里，需要加入 TS3 的网络：

```yaml
services:
  caddy:
    networks:
      - teamspeak

networks:
  teamspeak:
    external: true
    name: teamspeak_default
```

`header /config.js Cache-Control "no-store"` 是可选的，用来避免改了 `TS3_NAME`/`TS3_NOTICE` 后浏览器继续用旧的 `config.js`。

### nginx

```nginx
server {
    listen 443 ssl http2;
    server_name ts3.example.com;

    ssl_certificate     /etc/letsencrypt/live/ts3.example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/ts3.example.com/privkey.pem;

    location = /config.js {
        proxy_pass http://127.0.0.1:9988;
        add_header Cache-Control "no-store";
    }

    location / {
        proxy_pass http://127.0.0.1:9988;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

nginx 在同一个 Docker 网络里时，把 `proxy_pass` 改成 `http://ts3:8080`。

- 页面通过浏览器 `location.hostname` 自动获取域名，所以反代域名是 `ts3.example.com` 时，页面会自动显示 `ts3.example.com`，不需要设置 `TS3_HOST`。
- 如果 Web 用 `ts3.example.com`，语音用 `voice.example.com`，在 `.env` 里设置 `TS3_HOST=voice.example.com`。
- 语音端口是 UDP，不经过 Caddy/nginx；防火墙或云安全组需要单独放行 `9987/udp` 和 `30033/tcp`。
- 如果反代就在本机，可以把 compose 里的 Web 端口映射改成 `"127.0.0.1:${TS3_WEB_PORT:-9988}:8080"`，避免说明页直接暴露在公网。

## 数据与备份

容器入口启动时以 root 把 `./data`（容器内 `/var/ts3server`）的属主修正为 `ts3`（UID/GID `1000`），随后 TS3 和 httpd 都降权到 `ts3` 用户运行。数据目录里包含：

- `ts3server.sqlitedb`（以及 `-wal`、`-shm`）：服务器数据库
- `files/`：上传的文件、头像、频道图标
- `logs/`：日志
- `query_ip_allowlist.txt`、`query_ip_denylist.txt`、`ssh_host_rsa_key`
- 可选的 `licensekey.dat`（有 TeamSpeak 商业许可时放这里）

备份：

```bash
tar czf ts3-data-$(date +%F).tgz -C data .
```

恢复：

```bash
docker compose down
rm -rf data
mkdir -p data
tar xzf ts3-data-YYYY-MM-DD.tgz -C data
docker compose up -d
```

`./data` 已经在 `.gitignore` 里，不会被提交。容器启动时会自动修正属主，一般不需要手动 `chown`；如果数据目录放在 NFS 等不支持 `chown` 的文件系统上，需要自行保证 UID/GID `1000` 可写。

## 镜像

CI 在推送到 `main` 和 `v*` 标签时构建并推送两个 registry：

- Docker Hub：`eallion/teamspeak:latest`
- GHCR：`ghcr.io/eallion/teamspeak:latest`

`compose.yml` 默认使用 Docker Hub 镜像；换 GHCR 只需改成 `image: ghcr.io/eallion/teamspeak:latest`（包为 private 时先 `docker login ghcr.io`）。需要仓库 secrets `DOCKERHUB_USERNAME`、`DOCKERHUB_TOKEN`。

从源码构建：

```bash
docker build -t eallion/teamspeak:latest .
docker compose up -d
```

Dockerfile 里固定了 TS3 服务端版本和 SHA256（`ARG TS3_VERSION`、`ARG TS3_SHA256`），以及 Debian 基础镜像的 amd64 digest（`ARG DEBIAN_DIGEST`）。

`.github/workflows/upstream.yml` 每周一 03:00 UTC（北京时间 11:00）自动检查 TS3 官方稳定版和 `debian:bookworm-slim` 是否有更新；有更新时会自动更新 Dockerfile、提交到 `main` 并触发 `build.yml` 重新构建推送镜像。也可以在 Actions 里手动运行 `upstream` 工作流。

## 页面与性能

- 页面在 `web/` 下，纯 HTML/CSS/JS，无构建步骤、无外部字体、无外部图片、无第三方脚本；图标和 favicon 都是内联 SVG。
- 容器内用 busybox httpd 提供静态文件，入口脚本只在启动时生成一个很小的 `config.js`，请求路径上没有动态渲染。
- 支持系统浅色/深色模式（`prefers-color-scheme`）、键盘焦点、44px 点击区域、`prefers-reduced-motion` 和复制失败时自动选中文本。
- 想改文案或样式，直接编辑 `web/index.html`、`web/style.css`、`web/app.js` 后重新构建镜像即可。

## 监控端点

`/healthz` 返回 `200` 和 `ok`，支持 `HEAD`：

```bash
curl -I http://127.0.0.1:9988/healthz
```

容器自身的 healthcheck 会检查文件传输 TCP 端口和 `/healthz`。

## 许可与安全

- 镜像设置了 `TS3SERVER_LICENSE=accept`，启动容器即表示同意 TeamSpeak 3 Server 的许可协议；协议文件在镜像内 `/opt/ts3server/LICENSE`。
- 未购买许可时，TS3 服务端限制为 1 个虚拟服务器、32 个槽位。有许可时把 `licensekey.dat` 放进 `./data/licensekey.dat`（容器内 `/var/ts3server/licensekey.dat`）后重启容器。
- 容器入口以 root 修正 `./data` 属主后，会降权到 UID/GID `1000` 的 `ts3` 用户运行 TS3 和 httpd，并启用 `no-new-privileges`。
- ServerQuery 端口默认只绑定宿主机 `127.0.0.1`；不要把 `10011`/`10022` 直接暴露到公网。
- 首次启动日志里的 `token`、`serveradmin` 密码和 `apikey` 只显示一次，请妥善保存。

## 常见问题

**改了 `.env` 不生效？**
`docker compose up -d` 会重建容器并读取新的环境变量；如果页面还是旧的，强制刷新浏览器（`config.js` 可能被缓存）。

**页面显示的域名不对？**
页面默认用浏览器当前访问的域名。Web 域名和语音域名不同时，设置 `TS3_HOST` 为语音域名。

**忘记 serveradmin 密码或权限密钥？**
在 `.env` 里设置 `TS3_ADMIN_PASSWORD=新密码`，然后 `docker compose up -d` 可以重置 `serveradmin` 密码；权限密钥可以用 `serveradmin` 登录 ServerQuery（或 YaTQA）后执行 `tokenadd tokentype=0 tokenid1=6 tokenid2=0` 重新生成。详见上面「管理员」一节。

**修改语音端口后客户端连不上？**
改 `TS3_PORT` 后，compose 的宿主映射和容器监听端口会一起变，页面也会显示新端口；客户端需要用新端口连接，防火墙也要放行新端口。

![深色模式](assets/screenshot-dark.png)
