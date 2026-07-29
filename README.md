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

The `list` command provides a quick way to discover available instances and their SSM status:

```
$ sshaws --profile coaa --region us-east-2 list
SSM  Instance ID          Name                         State      Private IP      Platform
--------------------------------------------------------------------------------------------
✓    i-090be34d1601e9981  ssm-only-host                running    172.20.21.43    Linux
✓    i-0488cd2970458de73  ssm-ssh-host                 running    172.20.21.106   Linux
```

The `✓` in the SSM column confirms each instance has an active SSM agent and can be targeted by any of the identifiers shown (instance ID, name, or private IP).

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

Both `ansible.builtin.raw` (no Python dependency on the remote host) and `ansible.builtin.command` (requires Python) work over the SSM tunnel, enabling full Ansible management of private instances that have no traditional SSH access.

#### By Name Tag

```
$ ansible-playbook playbooks/hello.yml -l by_name

PLAY [Hello World via SSM] ****************************************************

TASK [Echo hello world (raw)] *************************************************
changed: [ssm-only-host]
changed: [ssm-ssh-host]

TASK [Show raw output] ********************************************************
ok: [ssm-ssh-host] => {
    "msg": "\nhello world!\n\n\n\n"
}
ok: [ssm-only-host] => {
    "msg": "\nhello world!\n\n\n\n"
}

TASK [Echo hello world (command)] *********************************************
changed: [ssm-only-host]
changed: [ssm-ssh-host]

TASK [Show command output] ****************************************************
ok: [ssm-ssh-host] => {
    "msg": "hello world!"
}
ok: [ssm-only-host] => {
    "msg": "hello world!"
}

PLAY RECAP *********************************************************************
ssm-only-host              : ok=4    changed=2    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0
ssm-ssh-host               : ok=4    changed=2    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0
```

#### By Instance ID

```
$ ansible-playbook playbooks/hello.yml -l by_instance_id

PLAY [Hello World via SSM] ****************************************************

TASK [Echo hello world (raw)] *************************************************
changed: [i-090be34d1601e9981]
changed: [i-0488cd2970458de73]

TASK [Show raw output] ********************************************************
ok: [i-0488cd2970458de73] => {
    "msg": "\nhello world!\n\n\n\n"
}
ok: [i-090be34d1601e9981] => {
    "msg": "\nhello world!\n\n\n\n"
}

TASK [Echo hello world (command)] *********************************************
changed: [i-0488cd2970458de73]
changed: [i-090be34d1601e9981]

TASK [Show command output] ****************************************************
ok: [i-0488cd2970458de73] => {
    "msg": "hello world!"
}
ok: [i-090be34d1601e9981] => {
    "msg": "hello world!"
}

PLAY RECAP *********************************************************************
i-0488cd2970458de73        : ok=4    changed=2    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0
i-090be34d1601e9981        : ok=4    changed=2    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0
```

#### By Private IP

```
$ ansible-playbook playbooks/hello.yml -l by_ip

PLAY [Hello World via SSM] ****************************************************

TASK [Echo hello world (raw)] *************************************************
changed: [172.20.21.43]
changed: [172.20.21.106]

TASK [Show raw output] ********************************************************
ok: [172.20.21.106] => {
    "msg": "\nhello world!\n\n\n\n"
}
ok: [172.20.21.43] => {
    "msg": "\nhello world!\n\n\n\n"
}

TASK [Echo hello world (command)] *********************************************
changed: [172.20.21.106]
changed: [172.20.21.43]

TASK [Show command output] ****************************************************
ok: [172.20.21.106] => {
    "msg": "hello world!"
}
ok: [172.20.21.43] => {
    "msg": "hello world!"
}

PLAY RECAP *********************************************************************
172.20.21.106              : ok=4    changed=2    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0
172.20.21.43               : ok=4    changed=2    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0
```

## License

[MIT](LICENSE) © 2026 Martin Forde <mforde84@gmail.com>, [Blik Labs](https://bliklabs.com).
