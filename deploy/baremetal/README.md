# OutcomeGo 裸机安装（Debian 13 VM，无 Docker）

把官方 Docker Compose 部署拆成 VM 内的原生 systemd 服务。VM 提供隔离，
里面不装 Docker。适用于 PVE 里一台 Debian 13 VM（建议 4 vCPU / 12 GB / 40 GB）。

## 安装

```sh
# 在 VM 里以 root 执行（把本目录拷进去）
./install.sh                 # 自动探测 VM 的 LAN IP
./install.sh --host=192.168.1.50   # 或指定 App 连接用的地址
./install.sh --with-office   # 可选：officekit + Python 办公库（deck 技能用）
```

脚本幂等：重跑即升级，密钥、数据库、bot 数据都保留。首次运行会在最后
交互创建 owner 账号（用户名 + 密码），之后 App 连 `http://<VM IP>:8787` 登录。

构建来源是本仓 `izerok/OutcomeGo-baremetal` 自身源码：上游
`jingyi0605/OutcomeGo` 产品 + 裸机部署 + 首启浏览器建号，**不含**功能
fork `izerok/OutcomeGo` 的产品功能（服务器切换、Bark/额外通知渠道、
活动面板、统筹群等都在那个仓）。`OUTCOMEGO_REF` 钉住要构建的
commit/tag/分支，默认跟本仓默认分支 `OutcomeGo`；qcow2 workflow 传它
正在构建的 commit SHA，镜像烤本仓自身源码且可复现，构建期断言
source ref、首启路由与上游插件清单，错源直接失败。
手动安装要可复现就显式钉版：`OUTCOMEGO_REF=<commit 或 tag> ./install.sh`。

升级到新版：`OUTCOMEGO_VERSION=<新版本> ./install.sh`（构建失败时旧版服务
不受影响，`current` 软链只在构建成功后切换）。

改账号：`sudo outcomego-reset-password`（显示当前用户名，回车保留），
或 `./install.sh --reset-account`。

## 首启建账号（qcow2 镜像）

预装镜像不含任何密钥、数据库和账号。开机后：

1. 首启自动生成密钥、建库、跑 schema（`outcomego-firstboot.service`），
   几分钟后服务就绪。**不需要先登录控制台。**
2. 浏览器打开 `http://<VM IP>:8787`，页面会显示创建 owner 账号的表单。
3. Setup 码在 VM 控制台 banner 上（登录提示上方，含 URL 和控制台账号）：
   一次性码，首启在本机生成，只存 0600 的 env 文件，不进 journal、不入镜像。
   输错限流（每 IP 5 次/10 分钟）；建号成功后码即作废，再次 setup 永久 409，
   下次开机 banner 与 env 里的码自动清除。
4. 码丢了/没看清：控制台登录后 `sudo outcomego-setup-token` 重签（旧码失效）；
   也可以 `sudo outcomego-create-account` 直接在控制台建号。
5. 控制台账号 `outcomego` / `outcomego`（默认密码不过期，登录后用 `passwd`
   改掉）。SSH 密码登录在镜像里显式禁用，只接受密钥；要用 SSH 先在控制台
   或 PVE cloud-init 里放公钥。

`OUTCOMEGO_AUTH_MODE=disabled` 可以关掉登录（env 文件里改后重启 server），
但这意味着局域网里任何人打开 8787 就是 owner 全权限，只适合完全隔离的
可信网络，默认不要开；开了它首启 setup 码也不再需要。

## 形态

| 组件 | 进程 | 端口 |
|---|---|---|
| server | `bun /opt/outcomego/current/server/main.js`（用户 box） | 8787（0.0.0.0） |
| worker | `node /opt/outcomego/current/worker/main.js`（用户 box） | 无监听 |
| computer | `bun .../apps/computer/dist/main.js`（root 监督，bot 进程降到 uid 1000） | 8790（内部）、6200–6299 noVNC、5900+ VNC（仅 localhost）、9300+ CDP（仅 localhost） |
| PostgreSQL | Debian 自带 17，库/角色 `outcomego` | 127.0.0.1:5432 |

目录布局复刻上游硬编码路径：`/home/box`（含 `sand-data`、`agent-data` 软链、
`.pi/agent`）、`/workspace`、`/box-store`、`/asset-store`、
`/usr/lib/outcomego/bin`（bun/node/google-chrome 等）、
`/usr/share/outcomego-desktop`。配置与密钥在 `/etc/outcomego/outcomego.env`
（0600，安装时随机生成，不入仓）。

常用命令：

```sh
systemctl status outcomego-computer outcomego-server outcomego-worker
journalctl -u outcomego-server -f
curl http://127.0.0.1:8787/api/v0/health
curl http://127.0.0.1:8790/health
```

## 与官方 Docker 版的差异

- **无容器隔离**：bot 有免密 sudo（与上游一致），VM 内没有安全边界，
  边界就是 VM 本身。不要把这台 VM 和其他重要服务混部。
- **每桌面内存限额关**：上游靠容器内 memory-init 辅助进程建 cgroup 子树，
  裸机未复刻；改用 systemd `MemoryMax=10G` 限整个 computer 服务
  （`systemd/outcomego-computer.service`，按 VM 内存调）。
- **浏览器网络隔离未启用**：上游 `OUTCOMEGO_COMPUTER_NETWORK=1` + tun2socks/
  nftables 那套没搬，bot 浏览器直连 VM 网络。
- **/usr/bin/chromium 是真浏览器**，不是上游的 screen-launch 包装；
  桌面图标和 computer 工具走 `google-chrome` + 独立 profile 不受影响，
  但 bot 在 shell 里直接敲 `chromium` 不会进分配给它的屏幕 profile。
- **apt 包回放**：bot 用 sudo apt 装的包直接进 VM 系统，升级/重装脚本
  不会清掉（上游靠 /usr/local 卷 + installs-cli replay，裸机天然持久）。
- **无 Caddy/自动 HTTPS**：8787 与 6200–6299 只放 LAN/Tailscale，
  不要公网端口转发；要公网访问自己在前面加反代 + HTTPS，
  并把 env 里 `OUTCOMEGO_PUBLIC_URL`/`OUTCOMEGO_AUTH_URL` 改成 https 地址。
- **office 工具链可选**：默认不装 officekit/Python 办公库/uv，
  deck 相关技能会缺件；`--with-office` 装一部分（uv 仍未装）。
- 官方 CLI（`outcomego setup/update/doctor`）不适用，运维走 systemd + 本脚本。

## 导入与控制台（PVE / 飞牛 fnOS）

qcow2 prerelease 三分片下载后拼接并核 SHA256SUMS，导入后磁盘扩到
40 GB、4 vCPU / 12 GB 起步。首启几分钟完成 provisioning，控制台
banner 显示 `http://<VM IP>:8787` 与一次性 setup 码，浏览器建 owner。

- **飞牛 fnOS（libvirt/KVM）VNC 只认 unix socket**：TCP VNC 打不开
  控制台。VM 定义里 graphics 须用 unix socket，例如
  `<graphics type='vnc' socket='/path/to/vnc.sock'/>`（或 fnOS 界面
  等价设置）；注意 fnOS 界面改设置可能覆盖自定义 XML，改完回查。
  这是宿主机侧配置，guest 内无法修复。
- 网络用 DHCP 且不绑 MAC/网卡名（netplan 按 `e*` 匹配），换 MAC、
  换虚拟网卡型号后仍能拿到地址；要静态 IP 自己改
  `/etc/netplan/99-outcomego.yaml` 后 `netplan apply`，并同步改 env
  里的 `OUTCOMEGO_PUBLIC_HOST`/`OUTCOMEGO_PUBLIC_URL`/
  `OUTCOMEGO_AUTH_URL`/`OUTCOMEGO_SCREEN_VIEWER_HOST` 后重启服务。
- SSH host key 首启在 sshd 启动前生成（drop-in + 失败重试），不再
  与 provisioning 竞争放弃；SSH 密码登录禁用，只接受密钥。
- computer 以 root 写凭据文件的问题由 `outcomego-fixperms.timer`
  每 30 秒把 `/home/box/.pi` 属主交回 box 兜底。

## 已知缺口

- 真机导入（fnOS/PVE）、VNC banner 目检、浏览器建号真点击以
  prerelease 说明的验证状态为准；CI 冒烟覆盖首启建号全链路。
- 上游升级若改 env 名、硬编码路径或构建方式，本脚本需跟着改。

## 上游同步（本仓不是 fork）

本仓是普通公开仓（非 GitHub fork）：上游 `jingyi0605/OutcomeGo`
历史 + 裸机部署 + 首启建号移植提交。同步上游新版靠手动 fetch
合并，不走 fork 的 Sync fork 按钮：

```sh
git remote add upstream https://github.com/jingyi0605/OutcomeGo.git
git fetch upstream
git merge upstream/OutcomeGo   # 上游默认分支；冲突集中在 auth/setup 与 README
# 解冲突后重跑 qcow2 workflow 冒烟，再发 prerelease
```

与功能 fork `izerok/OutcomeGo` 的差异：本仓不含服务器切换、
Bark/额外通知渠道、活动面板、统筹群、发送后终止等 fork 产品
功能；那些在功能 fork 里。裸机文件在旧仓暂保留不删。
