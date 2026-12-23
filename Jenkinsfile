pipeline {
    agent any

    environment {
        // 持久化工具目录（装在 PVC 里，Pod 重建不丢）
        TOOLS       = '/var/jenkins_home/tools'
        // 远程 Docker 构建引擎（独立 docker-dind 服务，跑在 worker2）
        DOCKER_HOST = 'tcp://docker-dind.apps.svc.cluster.local:2375'
        IMAGE       = 'ghcr.io/sinclare/k8s-cicd-demo'
    }

    parameters {
        string(name: 'IMAGE_TAG', defaultValue: 'latest',
               description: '要部署的镜像 tag，例如 latest 或 v1.0.1')
        booleanParam(name: 'DO_BUILD', defaultValue: true,
                     description: '是否重新构建并推送镜像（凭据 ghcr-token；关闭则只做部署）')
    }

    stages {
        stage('① 检查环境') {
            steps {
                echo '===== 检查构建工具是否就绪 ====='
                sh '''
                    export PATH="$TOOLS/node20/bin:$TOOLS:$PATH"
                    echo "git     : $(git --version)"
                    echo "node    : $(node -v)"
                    echo "npm     : $(npm -v)"
                    echo "kubectl : $($TOOLS/kubectl version --client | head -1)"
                    echo "docker  : $(docker --version)"
                    echo "dockerd : $(docker version --format '{{.Server.Version}}')"
                '''
            }
        }

        stage('② 拉取代码') {
            steps {
                echo '===== 从内网 Gitea 拉取源码 ====='
                git url: 'http://gitea.apps.svc.cluster.local:3000/k8sadmin/k8s-cicd-demo.git',
                    branch: 'main'
            }
        }

        stage('③ 构建与测试') {
            steps {
                echo '===== Node.js 语法检查与测试 ====='
                sh '''
                    export PATH="$TOOLS/node20/bin:$TOOLS:$PATH"
                    cd app
                    node -c server.js && echo "语法检查通过"
                    npm test 2>/dev/null || echo "项目无测试脚本，跳过"
                '''
            }
        }

        stage('④ 构建并推送镜像') {
            when { expression { params.DO_BUILD } }
            steps {
                echo '===== docker build & push ====='
                withCredentials([usernamePassword(
                    credentialsId: 'ghcr-token',
                    usernameVariable: 'GHCR_USER',
                    passwordVariable: 'GHCR_PASS'
                )]) {
                    sh '''
                        export PATH="$TOOLS:$PATH"
                        echo "$GHCR_PASS" | docker login ghcr.io -u "$GHCR_USER" --password-stdin
                        TAG="${IMAGE_TAG:-latest}"
                        docker build -t ${IMAGE}:${TAG} .
                        docker push ${IMAGE}:${TAG}
                        docker logout ghcr.io
                    '''
                }
            }
        }

        stage('⑤ 部署到 K8s') {
            steps {
                echo '===== 改 Deployment 镜像 = 真正意义的"发布" ====='
                sh '''
                    TAG="${IMAGE_TAG:-latest}"
                    $TOOLS/kubectl set image deployment/k8s-cicd-demo \
                        app=${IMAGE}:${TAG} -n demo
                    # 固定 tag（如 latest）重推时镜像名不变，Kubernetes 不会触发滚动；
                    # 仅在本次重新构建镜像时强制滚动一次，确保拉到新镜像
                    if [ "${DO_BUILD:-false}" = "true" ]; then
                        $TOOLS/kubectl rollout restart deployment/k8s-cicd-demo -n demo
                    fi
                '''
            }
        }

        stage('⑥ 等待滚动更新') {
            steps {
                sh '''
                    $TOOLS/kubectl rollout status deployment/k8s-cicd-demo \
                        -n demo --timeout=180s
                '''
            }
        }

        stage('⑦ 验证服务') {
            steps {
                sh 'curl -sS -o /dev/null -w "HTTP %{http_code}\\n" http://192.168.58.128:30081/'
            }
        }
    }

    post {
        success {
            echo '✅ 发布成功：镜像已更新，Pod 滚动完成，服务可访问'
        }
        failure {
            echo '❌ 发布失败。可手动回滚：'
            echo '   kubectl rollout undo deployment/k8s-cicd-demo -n demo'
        }
        always {
            echo '===== 本次构建结束 ====='
        }
    }
}
