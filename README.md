# sshaws_ansible_integration_testing

Integration testing framework that proves Ansible can manage private EC2 instances over AWS Systems Manager (SSM) — with no SSH daemon, no bastion hosts, and no public IPs — using [sshaws](https://github.com/blik616287/sshaws) as a drop-in SSH replacement.

## Terraform Infrastructure

Terraform provisions a minimal AWS environment in `us-east-2` for testing:

- **VPC** (172.20.0.0/16) with private subnets only — no internet-facing resources
- **Two EC2 instances** (Amazon Linux 2023, t3.micro) placed in a private subnet:
  - `ssm-only-host` — reachable exclusively through SSM
  - `ssm-ssh-host` — reachable through SSM with an SSH key pair attached
- **IAM instance profile** with the `AmazonSSMManagedInstanceCore` managed policy, which allows the SSM agent (pre-installed on Amazon Linux 2023) to register with the SSM service
- **TLS-generated SSH key pair** stored in Terraform state for instances that need key-based auth

State is managed remotely via Terraform Cloud (org `cfd-on-armada`, workspace `ssh-sbx-hllsnx`).

```bash
cd terraform
terraform init
terraform plan
terraform apply
```

## How sshaws Works

sshaws is a Python CLI tool (included as a Git submodule under `sshaws/`) that acts as a drop-in replacement for the `ssh` binary. Instead of opening a direct TCP connection to port 22, it tunnels through AWS SSM:

1. You invoke `sshaws <target>` where `<target>` can be an **instance ID** (`i-0488cd...`), a **Name tag** (`ssm-only-host`), or a **private IP** (`172.20.21.106`)
2. sshaws uses boto3 to resolve the target to an instance ID and look up instance metadata
3. It builds an SSH command with a `ProxyCommand` that calls `aws ssm start-session` using the `AWS-StartSSHSession` session document
4. The SSM agent on the EC2 instance brokers the connection — all traffic flows over HTTPS (port 443) to the SSM service endpoint, then to the instance's SSM agent

Because the connection is brokered by SSM, the instance needs **no open inbound ports, no public IP, and no running SSH daemon** for raw command execution. The only requirement is a running SSM agent with an IAM role that permits SSM access.

## Ansible Integration

The key to the integration is `ansible/ansible.cfg`:

```ini
[ssh_connection]
ssh_executable = sshaws
ssh_args =
pipelining = True
```

This tells Ansible to invoke `sshaws` instead of `ssh` for every connection. `ssh_args` is left empty because sshaws handles its own arguments. AWS profile and region are passed via `ansible_ssh_common_args` in the inventory:

```yaml
all:
  vars:
    ansible_ssh_common_args: "--profile coaa --region us-east-2 --ssm"
```

The inventory (`ansible/inventories/hosts.yml`) groups the same two instances three different ways, demonstrating that sshaws can resolve targets flexibly:

- **`by_name`** — hosts listed by their EC2 Name tag (e.g. `ssm-ssh-host`)
- **`by_instance_id`** — hosts listed by instance ID (e.g. `i-0488cd2970458de73`)
- **`by_ip`** — hosts listed by private IP (e.g. `172.20.21.106`)

All three groups reach the same instances. When Ansible runs a playbook, it invokes sshaws with the inventory hostname as the target, and sshaws resolves it accordingly.

### Running Playbooks

```bash
cd ansible

# Run against all hosts (every group, so each instance is hit 3 times)
ansible-playbook playbooks/hello.yml

# Run against a single targeting strategy
ansible-playbook playbooks/hello.yml -l by_name
ansible-playbook playbooks/hello.yml -l by_instance_id
ansible-playbook playbooks/hello.yml -l by_ip

# Run against one specific host
ansible-playbook playbooks/hello.yml -l ssm-ssh-host

# Ad-hoc commands
ansible by_name -m raw -a "uptime"
ansible by_name -m command -a "cat /etc/os-release"
```

Both `ansible.builtin.raw` (no Python dependency on the remote host) and `ansible.builtin.command` (requires Python) work over the SSM tunnel, enabling full Ansible management of private instances that have no traditional SSH access.
