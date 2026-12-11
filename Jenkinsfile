pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
        timeout(time: 30, unit: 'MINUTES')
    }

    environment {
        AWS_ACCOUNT_ID = '671096491414'
        AWS_REGION = 'ap-southeast-2'
        ECR_REPOSITORY = 'easydeploy'
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm

                script {
                    env.GIT_SHORT_SHA = sh(
                        script: 'git rev-parse --short=12 HEAD',
                        returnStdout: true
                    ).trim()

                    env.IMAGE_TAG = "git-${env.GIT_SHORT_SHA}-build-${env.BUILD_NUMBER}"

                    env.IMAGE_URI = "${env.AWS_ACCOUNT_ID}.dkr.ecr.${env.AWS_REGION}.amazonaws.com/${env.ECR_REPOSITORY}:${env.IMAGE_TAG}"

                    echo "Source commit: ${env.GIT_SHORT_SHA}"
                    echo "Image: ${env.IMAGE_URI}"
                }
            }
        }

        stage('Unit Tests') {
            steps {
                sh '''
                    set -eu

                    CI_VENV="/tmp/easydeploy-ci-${BUILD_NUMBER}"
                    rm -rf "$CI_VENV"

                    python3 -m venv "$CI_VENV"

                    trap 'rm -rf "$CI_VENV"' EXIT

                    "$CI_VENV/bin/pip" install \
                        --no-cache-dir \
                        -r app/requirements-dev.txt

                    PYTHONPATH="$WORKSPACE" \
                        "$CI_VENV/bin/python" -m pytest \
                        -q -p no:cacheprovider app/tests
                '''
            }
        }

        stage('Build Docker Image') {
            steps {
                sh '''
                    set -eu

                    docker buildx build \
                        --platform linux/amd64 \
                        --provenance=false \
                        --sbom=false \
                        --output type=docker \
                        --pull \
                        --no-cache \
                        -f docker/Dockerfile \
                        -t "$IMAGE_URI" \
                        .

                    docker image inspect "$IMAGE_URI" \
                        --format 'Built image: {{.Os}}/{{.Architecture}}'
                '''
            }
        }

        stage('Trivy Security Gate') {
            steps {
                sh '''
                    set -eu

                    mkdir -p /var/jenkins_home/.cache/trivy

                    trivy image \
                        --cache-dir /var/jenkins_home/.cache/trivy \
                        --timeout 15m \
                        --severity HIGH,CRITICAL \
                        --exit-code 1 \
                        "$IMAGE_URI"
                '''
            }
        }

        stage('Push to Amazon ECR') {
            steps {
                withCredentials([
                    usernamePassword(
                        credentialsId: 'aws-ecr-credentials',
                        usernameVariable: 'AWS_ACCESS_KEY_ID',
                        passwordVariable: 'AWS_SECRET_ACCESS_KEY'
                    )
                ]) {
                    sh '''#!/bin/bash
                        set -euo pipefail

                        ECR_REGISTRY="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

                        export AWS_DEFAULT_REGION="$AWS_REGION"

                        DOCKER_CONFIG="$(mktemp -d)"
                        chmod 700 "$DOCKER_CONFIG"
                        export DOCKER_CONFIG

                        cleanup() {
                            docker logout "$ECR_REGISTRY" >/dev/null 2>&1 || true
                            rm -rf "$DOCKER_CONFIG"
                        }
                        trap cleanup EXIT

                        echo "Authenticating with Amazon ECR..."

                        aws ecr get-login-password \
                            --region "$AWS_REGION" \
                            | docker login \
                                --username AWS \
                                --password-stdin "$ECR_REGISTRY"

                        echo "Pushing security-approved image..."
                        docker push "$IMAGE_URI"

                        echo "Successfully pushed: $IMAGE_URI"
                    '''
                }
            }
        }
    }

    post {
        success {
            echo 'SUCCESS: Tests passed, image built, Trivy gate passed, and image pushed to ECR.'
        }

        failure {
            echo 'FAILED: Pipeline stopped. A failed security scan prevents ECR publishing.'
        }

        always {
            sh '''
                docker image prune -f || true
            '''
        }
    }
}
