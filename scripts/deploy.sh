#!/usr/bin/env bash
# 本地一键部署脚本（用于快速验证，绕过 CI 直接用已有镜像）
set -euo pipefail

IMAGE="${1:-ghcr.io/YOUR_GITHUB_USERNAME/k8s-cicd-demo:latest}"

echo "=== 1. 创建命名空间 ==="
kubectl apply -f k8s/namespace.yaml

echo "=== 2. 替换镜像地址并部署 ==="
sed "s#ghcr.io/YOUR_GITHUB_USERNAME/k8s-cicd-demo:latest#${IMAGE}#" k8s/deployment.yaml | kubectl apply -f -

echo "=== 3. 部署 Service 和 Ingress ==="
kubectl apply -f k8s/service.yaml
kubectl apply -f k8s/ingress.yaml

echo "=== 4. 等待滚动更新 ==="
kubectl -n demo rollout status deployment/k8s-cicd-demo --timeout=180s

echo "=== 5. 查看状态 ==="
kubectl -n demo get pods,svc,ingress -o wide
