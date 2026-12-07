// Jenkins 备选流水线（如果你面试的岗位考 Jenkins，用这份）
pipeline {
    agent any

    environment {
        REGISTRY     = 'ghcr.io'
        IMAGE_NAME   = 'YOUR_GITHUB_USERNAME/k8s-cicd-demo'
        KUBECONFIG_CRED = 'kubeconfig-demo'
    }

    options {
        timeout(time: 30, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '10'))
        disableConcurrentBuilds()
        timestamps()
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
                script {
                    env.GIT_SHA = sh(script: 'git rev-parse --short HEAD', returnStdout: true).trim()
                    env.IMAGE_TAG = "${env.GIT_SHA}"
                }
            }
        }

        stage('Build & Push Image') {
            steps {
                script {
                    def img = docker.build("${REGISTRY}/${IMAGE_NAME}:${env.IMAGE_TAG}")
                    docker.withRegistry("https://${REGISTRY}", 'github-cred') {
                        img.push()
                        img.push('latest')
                    }
                }
            }
        }

        stage('Deploy to K3s') {
            steps {
                withCredentials([file(credentialsId: "${KUBECONFIG_CRED}", variable: 'KUBECONFIG')]) {
                    sh '''
                        kubectl apply -f k8s/namespace.yaml
                        kubectl -n demo set image deployment/k8s-cicd-demo \
                          app="${REGISTRY}/${IMAGE_NAME}:${IMAGE_TAG}"
                        kubectl -n demo rollout status deployment/k8s-cicd-demo --timeout=180s
                        kubectl apply -f k8s/service.yaml
                        kubectl apply -f k8s/ingress.yaml
                    '''
                }
            }
        }

        stage('Health Check') {
            steps {
                sh '''
                    kubectl -n demo get pods -o wide
                    kubectl -n demo exec deploy/k8s-cicd-demo -- \
                      node -e "require('http').get('http://localhost:8080/healthz', r => process.exit(r.statusCode===200?0:1))"
                '''
            }
        }
    }

    post {
        success {
            echo "Pipeline succeeded, image tag: ${env.IMAGE_TAG}"
        }
        failure {
            echo "Pipeline failed, check logs"
        }
        always {
            cleanWs()
        }
    }
}
