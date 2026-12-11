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
    }

    post {
        success {
            echo 'Tests passed. Docker image built and Trivy security gate passed.'
            echo 'Image is ready for the next ECR publishing stage.'
        }

        failure {
            echo 'Pipeline failed. ECR publishing and deployment were not performed.'
        }
    }
}
