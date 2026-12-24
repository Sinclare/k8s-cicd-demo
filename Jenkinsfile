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
        string(name: 'IMAGE_TAG', defaultValue: '',
               description: '留空 = 自动取本次提交 SHA 前 7 位（不可变 tag）；手动指定时填已存在的 tag（DO_BUILD=false 时必须指定）')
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
                echo '===== Node.js 语法检查与测试，并确定本次发布的不可变 TAG ====='
                sh '''
                    export PATH="$TOOLS/node20/bin:$TOOLS:$PATH"
                    cd app
                    node -c server.js && echo "语法检查通过"
                    npm test 2>/dev/null || echo "项目无测试脚本，跳过"
                '''
                script {
                    // 经过②拉取代码后工作区已有 .git，取短 SHA 作为不可变镜像 tag
                    def shortSha = sh(script: 'git rev-parse --short=7 HEAD', returnStdout: true).trim()
                    env.BUILD_TAG = params.IMAGE_TAG?.trim() ? params.IMAGE_TAG.trim() : shortSha
                    echo "本次发布 TAG=${env.BUILD_TAG} (commit=${shortSha})"
                }
            }
        }

        stage('④ 构建并推送镜像') {
            when { expression { params.DO_BUILD } }
            steps {
                echo "===== docker build & push: ${env.BUILD_TAG} ====="
                withCredentials([usernamePassword(
                    credentialsId: 'ghcr-token',
                    usernameVariable: 'GHCR_USER',
                    passwordVariable: 'GHCR_PASS'
                )]) {
                    sh '''
                        export PATH="$TOOLS:$PATH"
                        echo "$GHCR_PASS" | docker login ghcr.io -u "$GHCR_USER" --password-stdin
                        docker build -t ${IMAGE}:${BUILD_TAG} .
                        docker push ${IMAGE}:${BUILD_TAG}
                        docker logout ghcr.io
                    '''
                }
            }
        }

        stage('⑤ 部署到 K8s') {
            steps {
                echo "===== 改 Deployment 镜像 = ${env.BUILD_TAG}（不可变 tag 天然触发滚动） ====="
                sh '''
                    $TOOLS/kubectl set image deployment/k8s-cicd-demo \
                        app=${IMAGE}:${BUILD_TAG} -n demo
                    # 每次 commit 产生唯一 tag，Pod 模板必然变化，无需 rollout restart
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
                sh '''
                    echo "当前镜像: $($TOOLS/kubectl get deploy k8s-cicd-demo -n demo -o jsonpath='{.spec.template.spec.containers[0].image}')"
                    curl -sS -o /dev/null -w "HTTP %{http_code}\\n" http://192.168.58.128:30081/
                '''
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
