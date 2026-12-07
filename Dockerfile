# 多阶段构建：编译阶段用完整镜像，运行阶段用精简镜像
FROM node:20-alpine AS builder
WORKDIR /app
COPY app/package.json ./
COPY app/server.js ./

# 运行阶段：alpine 基础镜像只有几 MB
FROM node:20-alpine
WORKDIR /app
COPY --from=builder /app/package.json ./
COPY --from=builder /app/server.js ./

ENV NODE_ENV=production \
    PORT=8080

EXPOSE 8080

# 健康检查，K8s 探针会用这个端点
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s \
  CMD node -e "require('http').get('http://localhost:8080/healthz', r => process.exit(r.statusCode === 200 ? 0 : 1)).on('error', () => process.exit(1))"

CMD ["node", "server.js"]
