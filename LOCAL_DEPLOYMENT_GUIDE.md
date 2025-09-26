# OptScale Local Deployment Guide

## Overview
This guide documents the complete process of deploying OptScale locally on a single-node Kubernetes cluster for development purposes.

## Prerequisites
- Ubuntu/Linux system with WSL2 (tested on WSL2)
- At least 8GB RAM
- 50GB+ free disk space
- Docker/containerd runtime
- Kubernetes cluster

## Initial Setup (One-time)

### 1. System Preparation
```bash
# Disable swap (required for Kubernetes)
sudo swapoff -a

# Install required packages
sudo apt update
sudo apt install -y python3-pip python3-venv ansible curl

# Install Ansible Kubernetes collection
ansible-galaxy collection install kubernetes.core
```

### 2. Environment Setup
```bash
# Navigate to project directory
cd /home/shiva_123/optscale

# Create and activate virtual environment
python3 -m venv .venv
source .venv/bin/activate

# Install Python dependencies
pip install -r requirements.txt
```

### 3. Kubernetes Installation
```bash
# Install Kubernetes using Ansible
cd optscale-deploy
ansible-playbook -i inventory/localhost install_k8s.yml

# Initialize Kubernetes cluster
sudo kubeadm init --pod-network-cidr=10.244.0.0/16

# Configure kubectl
sudo cp /etc/kubernetes/admin.conf $HOME/.kube/config
sudo chown $(id -u):$(id -g) $HOME/.kube/config

# Install Flannel network plugin
kubectl apply -f https://raw.githubusercontent.com/flannel-io/flannel/master/Documentation/kube-flannel.yml

# Allow pods to run on control plane
kubectl label node $(hostname) node-role.kubernetes.io/control-plane=""
```

### 4. Build Docker Images
```bash
# Build all OptScale images locally
cd /home/shiva_123/optscale
./build.sh --use-nerdctl
```

### 5. Create Demo Configuration
```bash
# Create demo configuration file
cat > /home/shiva_123/optscale/optscale-deploy/overlay/demo_config.yml << 'EOF'
# Demo configuration for OptScale - no cloud credentials needed
secrets:
  cluster: fc83d31-461d-44c5-b4d5-41a32d6c36a1

# Fix port configuration for NodePort services
elk:
  service:
    logstash_tcp_port: 30001
    logstash_udp_port: 30001

# Demo mode - no cloud service credentials needed
service_credentials: {}
EOF
```

### 6. Create TLS Certificate
```bash
# Create self-signed certificate for ingress
openssl req -x509 -newkey rsa:4096 -keyout /tmp/tls.key -out /tmp/tls.crt -days 365 -nodes -subj "/CN=localhost"
kubectl create secret tls defaultcert --key=/tmp/tls.key --cert=/tmp/tls.crt
```

### 7. Deploy OptScale
```bash
# Navigate to deployment directory
cd /home/shiva_123/optscale/optscale-deploy
source .venv/bin/activate

# Deploy OptScale with local images
python runkube.py optscale-demo local --no-pull --overlay demo_config.yml
```

## Daily Usage Commands

### Quick Start (After System Restart)
```bash
# 1. Restart Kubernetes services
sudo systemctl restart containerd
sudo systemctl restart kubelet

# 2. Check cluster status
kubectl get nodes

# 3. If cluster is not running, reinitialize
sudo kubeadm reset --force
sudo kubeadm init --pod-network-cidr=10.244.0.0/16
sudo cp /etc/kubernetes/admin.conf $HOME/.kube/config
sudo chown $(id -u):$(id -g) $HOME/.kube/config
kubectl apply -f https://raw.githubusercontent.com/flannel-io/flannel/master/Documentation/kube-flannel.yml
kubectl label node $(hostname) node-role.kubernetes.io/control-plane=""

# 4. Redeploy OptScale
cd /home/shiva_123/optscale/optscale-deploy
source .venv/bin/activate
python runkube.py optscale-demo local --no-pull --overlay demo_config.yml

# 5. Set up port forwarding
kubectl port-forward service/ngui 8080:80 &
```

### Access URLs
- **Web Interface**: http://localhost:8080
- **API**: http://localhost:8080/api/v2
- **Admin Panel**: http://localhost:8080/admin

### Useful Commands

#### Check Service Status
```bash
# Check all pods
kubectl get pods

# Check services
kubectl get services

# Check ingress
kubectl get ingress
```

#### Port Forwarding
```bash
# Forward web interface
kubectl port-forward service/ngui 8080:80 &

# Forward API service
kubectl port-forward service/rest_api 8000:80 &

# Forward other services as needed
kubectl port-forward service/insider 8001:80 &
```

#### Logs and Debugging
```bash
# View pod logs
kubectl logs <pod-name>

# Follow logs
kubectl logs -f <pod-name>

# Describe pod for troubleshooting
kubectl describe pod <pod-name>
```

#### Cleanup
```bash
# Stop port forwarding
pkill -f "kubectl port-forward"

# Delete OptScale deployment
kubectl delete namespace optscale-demo

# Reset Kubernetes cluster
sudo kubeadm reset --force
```

## Troubleshooting

### Common Issues

#### 1. Kubernetes Cluster Not Running
```bash
# Check kubelet status
sudo systemctl status kubelet

# Restart services
sudo systemctl restart containerd
sudo systemctl restart kubelet
```

#### 2. Pods Not Starting
```bash
# Check node status
kubectl get nodes

# Check pod events
kubectl describe pod <pod-name>

# Check if control plane allows pod scheduling
kubectl label node $(hostname) node-role.kubernetes.io/control-plane=""
```

#### 3. Network Issues
```bash
# Check Flannel status
kubectl get pods -n kube-flannel

# Restart Flannel
kubectl delete pods -n kube-flannel --all
```

#### 4. Image Build Issues
```bash
# Rebuild images
cd /home/shiva_123/optscale
./build.sh --use-nerdctl

# Check if images exist
nerdctl images | grep optscale
```

#### 5. Port Forwarding Issues
```bash
# Check if port is in use
netstat -tlnp | grep :8080

# Kill existing port forwarding
pkill -f "kubectl port-forward"

# Start fresh port forwarding
kubectl port-forward service/ngui 8080:80 &
```

## File Modifications Made

### 1. Dockerfile Fixes
- **jira_ui/Dockerfile**: Commented out `prune_node_modules.sh` execution
- **ngui/Dockerfile**: Commented out `prune_node_modules.sh` execution

### 2. Script Permissions
```bash
# Fixed execute permissions
chmod +x build.sh
chmod +x runkube.py

# Fixed line endings
dos2unix build.sh
dos2unix runkube.py
```

## Architecture Overview

OptScale consists of multiple microservices:
- **ngui**: Web interface (React frontend)
- **rest_api**: Backend API service
- **insider**: Cost optimization engine
- **insider_worker**: Background processing
- **jira_ui**: Jira integration
- **elk**: Logging and monitoring stack
- **postgres**: Database
- **redis**: Caching layer

## Development Workflow

1. **Make code changes** in the respective service directories
2. **Rebuild images**: `./build.sh --use-nerdctl`
3. **Redeploy**: `python runkube.py optscale-demo local --no-pull --overlay demo_config.yml`
4. **Access**: http://localhost:8080

## Notes
- This setup is for local development only
- No cloud credentials are required (demo mode)
- All services run on a single node
- Data is not persisted between system restarts
- For production deployment, refer to the official OptScale documentation
