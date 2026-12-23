# K8s CI/CD 实战项目

一个零依赖的 Node.js API 服务 + 完整 CI/CD 流水线,专门用于在 **K3s 集群**上练习 DevOps 全流程。适合面试前动手实操,简历上也能讲清楚每个环节。

## 项目特点

- **零依赖应用**:原生 Node.js http 模块,不需要 npm install,镜像小、构建快,国内网络友好
- **完整 CI/CD**:GitHub Actions 自动构建镜像 → 推送 GHCR → 部署到 K3s
- **适配 NAT 集群**:CD 用 self-hosted runner,解决云端 runner 访问不了内网集群的问题
- **生产级 manifest**:滚动更新、探针、资源限制、安全上下文一应俱全
- **多部署方式**:原生 YAML + Helm Chart + Jenkinsfile,面试考什么都覆盖
- **可观测**:返回 Pod IP / Node 名 / 版本号,直观验证负载均衡和滚动更新

## 技术栈

| 环节 | 技术 |
|---|---|
| 应用 | Node.js 20(原生 http,零依赖) |
| 容器 | Docker 多阶段构建,alpine 基础镜像 |
| 镜像仓库 | GitHub Container Registry (GHCR) |
| CI/CD | GitHub Actions(主)+ Jenkinsfile(备选) |
| 编排 | K3s / Kubernetes 1.31 |
| 入口 | ingress-nginx |
| 打包 | 原生 YAML + Helm 3 |

## 项目结构

```
k8s-cicd-demo/
├── app/
│   ├── server.js              # 应用代码(零依赖)
│   └── package.json
├── Dockerfile                 # 多阶段构建
├── .github/workflows/ci-cd.yml # GitHub Actions 流水线
├── Jenkinsfile                # Jenkins 流水线(备选)
├── k8s/                       # 原生部署清单
│   ├── namespace.yaml
│   ├── deployment.yaml
│   ├── service.yaml
│   └── ingress.yaml
├── helm/k8s-cicd-demo/        # Helm Chart
│   ├── Chart.yaml
│   ├── values.yaml
│   └── templates/
├── scripts/deploy.sh          # 本地一键部署
└── docs/CI-CD-GUIDE.md        # 详细操作文档
```

## API 端点

| 路径 | 说明 |
|---|---|
| `GET /` | 返回版本、Pod IP、Node 名等信息 |
| `GET /healthz` | 存活探针端点 |
| `GET /readyz` | 就绪探针端点 |

## 快速开始

### 方式一:本地验证(不配 CI/CD,用 ConfigMap 挂载代码)

这个方式无需构建镜像,直接用公共 node 镜像 + ConfigMap 挂载应用代码,适合快速验证:

```bash
# 1. 创建命名空间并把应用代码放进 ConfigMap
kubectl apply -f k8s/namespace.yaml
kubectl -n demo create configmap app-code --from-file=server.js=app/server.js

# 2. 部署(用本地验证版 deployment,从 ConfigMap 挂载代码)
kubectl apply -f k8s/deployment-local.yaml
kubectl apply -f k8s/service.yaml
kubectl apply -f k8s/ingress.yaml

# 3. 等待就绪并验证
kubectl -n demo rollout status deployment/k8s-cicd-demo --timeout=180s
curl -H 'Host: demo.cicd.local' http://<节点IP>:30080/

# 或者用 scripts/deploy.sh 传入你自己的镜像
bash scripts/deploy.sh your-registry/your-image:tag
```

> **生产环境不要用 ConfigMap 挂载代码**——这里只是为了本地快速验证。正式流程走 CI 构建镜像。

### 方式二:完整 CI/CD(推荐)

见 [docs/CI-CD-GUIDE.md](docs/CI-CD-GUIDE.md),包含从上传 GitHub 到自动部署的完整步骤。

### 方式三:Helm 部署

```bash
helm install demo ./helm/k8s-cicd-demo -n demo --create-namespace \
  --set image.repository=ghcr.io/YOUR_USERNAME/k8s-cicd-demo
```

## 面试讲解要点

1. **为什么用多阶段构建?** 减小镜像体积,build 阶段的依赖不进入运行镜像。
2. **liveness 和 readiness 探针区别?** liveness 失败重启容器,readiness 失败摘除流量。
3. **maxSurge/maxUnavailable 如何保证零停机?** maxUnavailable=0 保证更新期间始终有可用副本。
4. **为什么 CD 用 self-hosted runner?** 集群是 NAT 内网 IP,GitHub 云端 runner 无法访问,self-hosted runner 装在与集群同网的宿主机上。
5. **GHCR 镜像如何在国内拉取?** 配置 containerd 镜像加速,或用自建 Harbor。

## License

MIT

<!-- Jenkins Webhook auto-trigger test 2026-12-23 13:05:46 -->
<!-- Gitea webhook auto trigger verify 13:07:39 -->
<!-- webhook allowlist verify 13:13:18 -->
