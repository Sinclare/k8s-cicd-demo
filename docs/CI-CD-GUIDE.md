# 完整 CI/CD 操作指南

本文档手把手带你把项目上传到 GitHub,配置完整的 CI/CD 流水线,实现 **git push 一行命令自动部署到 K3s 集群**。

---

## 整体流程回顾

```
本地改代码 → git push → GitHub Actions 触发
    → 构建 Docker 镜像 → 推送到 GHCR
    → self-hosted runner 执行 kubectl 部署
    → K3s 集群滚动更新 → Ingress 对外访问
```

---

## 第一步:准备 GitHub 账号和仓库

1. 注册/登录 GitHub:https://github.com
2. 新建一个仓库,名字比如 `k8s-cicd-demo`,**设为 Public**(GHCR 免费额度对公开仓库友好)
3. 本地初始化并推送代码:

```bash
cd k8s-cicd-demo
git init
git add .
git commit -m "Initial commit: K8s CI/CD demo project"
git branch -M main
git remote add origin https://github.com/YOUR_GITHUB_USERNAME/k8s-cicd-demo.git
git push -u origin main
```

> 把 `YOUR_GITHUB_USERNAME` 换成你的 GitHub 用户名。

---

## 第二步:开启 GHCR 的 Actions 写权限

GHCR(GitHub Container Registry)用 `GITHUB_TOKEN` 自动认证,但要开启写权限:

1. 仓库 → **Settings** → **Actions** → **General**
2. 找到 **Workflow permissions**,选 **Read and write permissions**
3. 勾选 **Allow GitHub Actions to create and approve pull requests**
4. 保存

这样 workflow 里的 `packages: write` 才能推送镜像。

---

## 第三步:在宿主机安装 self-hosted runner

> **为什么需要?** 你的 K3s 集群是 NAT 内网 IP(192.168.58.x),GitHub 云端 runner 访问不了。self-hosted runner 装在你的 Windows 宿主机上(已有 kubectl 和 kubeconfig),它能访问集群。

1. 仓库 → **Settings** → **Actions** → **Runners** → **New self-hosted runner**
2. 选择 **Windows** → **x64**,页面会给出下载和配置命令
3. 在宿主机 PowerShell 里按顺序执行(把 `YOUR_GITHUB_USERNAME` 和 token 换成页面显示的真实值):

```powershell
# 下载 runner(在页面给出的目录里执行)
mkdir actions-runner; cd actions-runner
Invoke-WebRequest -Uri https://github.com/actions/runner/releases/download/v2.XXX/actions-runner-win-x64-2.XXX.zip -OutFile actions-runner.zip
Expand-Archive actions-runner.zip -DestinationPath .

# 配置(token 从页面复制,有效期 1 小时)
./config.cmd --url https://github.com/YOUR_GITHUB_USERNAME/k8s-cicd-demo --token XXXXXXXXXXXXXXXXXXXXXXXX --name my-k3s-runner --labels self-hosted

# 启动(前台运行,会显示 "Listening for jobs")
./run.cmd
```

4. 回到 GitHub 页面,看到 runner 状态变成 **Idle**(绿色圆点)就成功了。

**想让 runner 开机自启?** 配置时选择以 service 安装,或者用任务计划程序。

> **注意**:runner 执行 `kubectl` 需要能找到它。宿主机的 `C:\Users\honor\bin\kubectl.exe` 已在 PATH 里,workflow 里用 `shell: bash`,确保 Git Bash 能访问 kubectl。如果报找不到,在 workflow 里用绝对路径调用。

---

## 第四步:配置集群拉取 GHCR 镜像

GHCR 的公开镜像可以直接拉,但国内网络可能慢。两个选择:

**选择 A:直接用(镜像公开时)**
无需配置,跳过这步。

**选择 B:配置 imagePullSecret(镜像私有时)**
在 GitHub → Settings → Developer settings → Personal access tokens 生成一个 `read:packages` 权限的 token,然后在集群创建 secret:

```bash
kubectl -n demo create secret docker-registry ghcr-secret \
  --docker-server=ghcr.io \
  --docker-username=YOUR_GITHUB_USERNAME \
  --docker-password=YOUR_PAT_TOKEN \
  --docker-email=YOUR_EMAIL

# 在 deployment.yaml 的 spec.template.spec 下加:
# imagePullSecrets:
#   - name: ghcr-secret
```

---

## 第五步:触发完整流水线

一切就绪后:

```bash
# 随便改点东西(比如改 README),然后提交
git add .
git commit -m "Trigger CI/CD pipeline"
git push origin main
```

然后到 GitHub 仓库的 **Actions** 标签页,能看到流水线在跑:

1. **build-and-push** job(云端):checkout → buildx → 登录 GHCR → 构建推送镜像
2. **deploy** job(self-hosted):kubectl set image → 滚动更新 → 验证

两个 job 都变绿后,部署完成。

---

## 第六步:验证部署结果

```bash
# 查看 Pod(应该 3 个副本全 Running)
kubectl -n demo get pods -o wide

# 查看 Service 和 Ingress
kubectl -n demo get svc,ingress

# 通过 Ingress 访问(带 Host 头)
curl -H 'Host: demo.cicd.local' http://<任意节点IP>:30080/

# 应该看到 JSON 响应,包含 version、hostname、pod_ip
```

在宿主机浏览器访问,先加 hosts 解析:
```
192.168.58.128  demo.cicd.local
```
然后访问 `http://demo.cicd.local:30080/`。

---

## 常见问题排查

| 现象 | 原因 | 解决 |
|---|---|---|
| deploy job 一直排队不执行 | self-hosted runner 没在线 | 检查 runner 的 `run.cmd` 是否在跑,GitHub 页面是否 Idle |
| 推镜像报 denied | GHCR 权限没开 | Settings → Actions → Workflow permissions 改成 Read and write |
| Pod 卡 ImagePullBackOff | 集群拉不到 GHCR 镜像 | 检查镜像是否公开,或配置 imagePullSecret |
| kubectl 找不到 | runner 环境变量没 PATH | workflow 里用 kubectl 绝对路径 |
| Pod OOMKilled | limits 设太小 | 调大 deployment.yaml 里的 memory limits |
| 滚动更新卡住 | 探针失败 | `kubectl describe pod` 看 Events,检查探针路径 |

---

## 面试时能讲的亮点

1. **CI/CD 解耦**:CI 在云端跑(用免费资源),CD 用 self-hosted(解决内网访问),职责清晰。
2. **零停机部署**:RollingUpdate + maxUnavailable=0 + 探针,保证更新期间服务不中断。
3. **镜像安全**:多阶段构建 + 非 root 运行 + alpine 精简基础镜像。
4. **可回滚**:`kubectl rollout undo deployment/k8s-cicd-demo -n demo` 一键回滚。
5. **可观测**:应用返回 Pod IP/Node 名,直观展示负载均衡效果;探针端点标准化。
6. **GitOps 演进**:可以进一步用 ArgoCD 监听镜像变化自动同步(面试加分)。
