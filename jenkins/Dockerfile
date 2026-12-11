FROM jenkins/jenkins:lts-jdk21

USER root

# Install system utilities and the Docker CLI repository.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       ca-certificates \
       curl \
       gnupg \
       lsb-release \
       python3 \
       python3-venv \
       python3-pip \
       openssh-client \
       git \
       jq \
       unzip \
    && install -m 0755 -d /etc/apt/keyrings \
    && curl -fsSL https://download.docker.com/linux/debian/gpg \
       -o /etc/apt/keyrings/docker.asc \
    && chmod a+r /etc/apt/keyrings/docker.asc \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
       > /etc/apt/sources.list.d/docker.list

# Add the official Trivy package repository.
RUN curl -fsSL https://aquasecurity.github.io/trivy-repo/deb/public.key \
    | gpg --dearmor -o /usr/share/keyrings/trivy.gpg \
    && echo "deb [signed-by=/usr/share/keyrings/trivy.gpg] https://aquasecurity.github.io/trivy-repo/deb generic main" \
       > /etc/apt/sources.list.d/trivy.list

# Install Docker CLI and Trivy.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       docker-ce-cli \
       docker-buildx-plugin \
       trivy \
    && rm -rf /var/lib/apt/lists/*

# Install AWS CLI v2.
RUN case "$(dpkg --print-architecture)" in \
       amd64) AWS_ARCH="x86_64" ;; \
       arm64) AWS_ARCH="aarch64" ;; \
       *) echo "Unsupported architecture"; exit 1 ;; \
    esac \
    && curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-${AWS_ARCH}.zip" \
       -o /tmp/awscliv2.zip \
    && unzip -q /tmp/awscliv2.zip -d /tmp \
    && /tmp/aws/install \
    && rm -rf /tmp/aws /tmp/awscliv2.zip

# Install Ansible in an isolated Python environment.
RUN python3 -m venv /opt/ansible \
    && /opt/ansible/bin/pip install --no-cache-dir \
       "ansible-core>=2.19,<2.20" \
    && ln -s /opt/ansible/bin/ansible /usr/local/bin/ansible \
    && ln -s /opt/ansible/bin/ansible-playbook /usr/local/bin/ansible-playbook

# Install Jenkins Pipeline and credential-related plugins.
USER jenkins

RUN jenkins-plugin-cli --plugins \
    "workflow-aggregator git credentials-binding ssh-agent pipeline-stage-view"
