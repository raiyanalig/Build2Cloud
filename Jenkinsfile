
pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
        timeout(time: 40, unit: 'MINUTES')
    }

    parameters {
        string(
            name: 'DEPLOY_HOST',
            defaultValue: '3.107.6.46',
            description: 'Public IPv4 address of the EasyDeploy EC2 instance'
        )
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

                    env.IMAGE_TAG =
                        "git-${env.GIT_SHORT_SHA}-build-${env.BUILD_NUMBER}"

                    env.IMAGE_URI =
                        "${env.AWS_ACCOUNT_ID}.dkr.ecr.${env.AWS_REGION}.amazonaws.com/${env.ECR_REPOSITORY}:${env.IMAGE_TAG}"

                    env.DEPLOY_HOST = params.DEPLOY_HOST?.trim()

                    if (!env.DEPLOY_HOST) {
                        error('DEPLOY_HOST must not be empty.')
                    }

                    echo "Source commit: ${env.GIT_SHORT_SHA}"
                    echo "Image: ${env.IMAGE_URI}"
                    echo "Deployment target: ${env.DEPLOY_HOST}"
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

        stage('Deploy to EC2') {
            steps {
                sshagent(credentials: ['easydeploy-ec2-ssh']) {
                    sh '''#!/bin/bash
                        set -euo pipefail

                        echo "Validating EC2 deployment address..."

                        python3 -c \
                          'import ipaddress, os; ipaddress.IPv4Address(os.environ["DEPLOY_HOST"])'

                        mkdir -p "$HOME/.ssh" "$WORKSPACE/.ci"
                        chmod 700 "$HOME/.ssh"

                        KNOWN_HOSTS="$HOME/.ssh/known_hosts"
                        touch "$KNOWN_HOSTS"
                        chmod 600 "$KNOWN_HOSTS"

                        if ! ssh-keygen -F "$DEPLOY_HOST" \
                            -f "$KNOWN_HOSTS" >/dev/null 2>&1; then

                            echo "Registering EC2 SSH host key..."

                            ssh-keyscan -T 10 -H "$DEPLOY_HOST" \
                                >> "$KNOWN_HOSTS"
                        fi

                        INVENTORY="$WORKSPACE/.ci/hosts.ini"

                        cat > "$INVENTORY" <<EOF
[easydeploy]
ec2-server ansible_host=${DEPLOY_HOST} ansible_user=ubuntu
EOF

                        echo "Testing Jenkins SSH access to EC2..."

                        ssh \
                            -o BatchMode=yes \
                            -o StrictHostKeyChecking=yes \
                            "ubuntu@${DEPLOY_HOST}" \
                            'echo "Jenkins SSH connection successful"'

                        echo "Testing Ansible connectivity..."

                        ansible easydeploy \
                            -i "$INVENTORY" \
                            -m ping

                        echo "Deploying approved ECR image..."

                        ansible-playbook \
                            -i "$INVENTORY" \
                            ansible/playbooks/deploy-ecr.yml \
                            --extra-vars "easydeploy_image=${IMAGE_URI}"

                        echo "Checking deployed application health..."

                        ansible easydeploy \
                            -i "$INVENTORY" \
                            -m uri \
                            -a 'url=http://127.0.0.1/health method=GET status_code=200'

                        echo "SUCCESS: EC2 deployment and health check completed."
                    '''
                }
            }
        }
    }

    post {
        success {
            echo 'SUCCESS: Tests passed, Trivy gate passed, image pushed to ECR, and EC2 deployment verified.'
        }

        failure {
            echo 'FAILED: Pipeline stopped. Check the failed stage. Ansible deployment includes rollback handling.'
        }

        always {
            sh '''
                docker image prune -f || true
            '''
        }
    }
}
