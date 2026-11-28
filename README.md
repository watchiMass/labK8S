# CKA Lab — exam-style training environment

Vagrant Kubernetes cluster (1 control plane + 2 workers) with an XFCE desktop
that reproduces the CKA exam environment: terminal, Firefox, VSCodium,
virtual keyboard, `candidate@base` prompt, and a local ExamUI (questions on the
left, 70-min timer, noVNC Remote Desktop on the right).

The exercises are in [cka-practice-labs/](cka-practice-labs/), organized
by CKA domain: `troubleshooting/`, `architecture/`, `networking/`,
`mini-exams/` and `killercoda/`. Each exercise has its own `setup.sh`, `README.md`,
`validate.sh`, `reset.sh` and `solution.md` (solutions in English). The
`killercoda/` series groups 49 additional exercises imported from the public
CKA-KillerCoda collection and adapted to the lab cluster.

## Architecture

| Role | Vagrant VM | Hostname / K8s node | IP | CPU / RAM / Disk |
|---|---|---|---|---|
| Control plane + desktop | `cp1` | `base` | 192.168.56.10 | 4 / 6 GB / 40 GB |
| Worker | `w1` | `node01` | 192.168.56.11 | 2 / 2 GB / 20 GB |
| Worker | `w2` | `node02` | 192.168.56.12 | 2 / 2 GB / 20 GB |

- Ubuntu 24.04, containerd, kubeadm/kubelet/kubectl, Cilium.
- Desktop user `candidate`, passwordless sudo (UID assigned
  automatically, because the cloud image already reserves 1000/1001).
- `vagrant` remains the provisioning and `vagrant ssh` user.
- `candidate@base` can run `ssh node01` / `ssh node02` without a password
  (required for B06 and D14).

## Getting started

Prerequisites: Vagrant + libvirt/KVM, about 10 GB of free RAM for the VMs,
80 GB of disk, Internet access from the VMs.

```bash
vagrant validate
vagrant up          # first launch: 20 to 30 minutes
```

The first `vagrant up` installs XFCE, Firefox, VSCodium, noVNC, Cilium and the
Kubernetes images. The provisioners are idempotent: `kubeadm init/join` is not
re-run if the cluster already exists.

## Access

| Service | URL / host | Credentials |
|---|---|---|
| ExamUI (main) | <http://192.168.56.10:8080/> | — |
| noVNC direct (fallback) | <http://192.168.56.10:6080/vnc.html> | VNC password `cka-lab1` |
| RDP (fallback) | `192.168.56.10:3389` | `candidate` / `candidate` |
| SSH base | `bash scripts/ssh-base.sh` | `provision/.lab_key` key |
| SSH workers | `ssh candidate@192.168.56.11` (from base) | lab key |

Open the ExamUI in your host's browser (Firefox or Chromium), not
in the desktop's Firefox. The services are on the libvirt private network,
accessible only from the host.

Passwords configurable before `vagrant up`:

```bash
export CKA_DESKTOP_PASSWORD='candidate'   # SSH/RDP
export CKA_VNC_PASSWORD='cka-lab1'       # VNC (8 characters max)
```

`CKA_VNC_PASSWORD` is truncated to 8 characters, the limit of VNC authentication.

## The exam desktop

- XFCE with a blue wallpaper, top panel (Applications, Terminal, clock)
  and bottom dock (Terminal, VSCodium, Firefox, Keyboard, File Manager).
- Dark terminal opened at login, `candidate@base:~$` prompt.
- Firefox installed as a `.deb` (not the Ubuntu snap), home page
  `https://kubernetes.io/docs/home/`.
- VSCodium, Onboard virtual keyboard, Thunar.
- **FR AZERTY keyboard by default** (user choice). The real exam uses
  a **US QWERTY** keyboard: switch with `cka-keyboard us` (or the keyboard icon
  in the panel after adding US to it), and redo at least one timed session
  in US.
- Dedicated XFCE session on `DISPLAY=:1` (Xvfb 1920×1080), served by x11vnc +
  websockify. `xrdp` remains available as a fallback.

### Copy/paste

- In the terminal: `Ctrl+Shift+C` / `Ctrl+Shift+V`.
- From the ExamUI: the "Copy to desktop" buttons send the text to the
  remote clipboard; then paste with `Ctrl+Shift+V` in the terminal.
- For text copied in the host's browser, open noVNC's Clipboard side panel
  and paste it into its text area. Leave the area (for example
  with Tab) to send it to the desktop. To retrieve text, copy it in the
  desktop and then copy it from this noVNC panel.
- Over RDP, the clipboard works directly between the host and the session.

### Firefox

Firefox uses its normal settings, with no managed policy or site filter.
Launch it with its icon in the desktop dock, or from its terminal with
`firefox`. HTTP(S) links in a question open in this Firefox via the ExamUI.

## The labs

The repo is copied to `~/cka-practice-labs` on `base` (writable, because the
scripts write into the question directories).

From the desktop terminal:

```bash
cd ~/cka-practice-labs/troubleshooting/05-service-reachability
bash setup.sh
cat README.md
bash validate.sh
bash reset.sh

# The 49 Killercoda exercises follow the same workflow
cd ~/cka-practice-labs/killercoda/01-pod-basics
```

The ExamUI displays the question and a "Lab helper" box with these commands.
The `killercoda` series appears there as a fifth category.

The GitHub repository is cloned on the host; the `~/cka-practice-labs` copy in the VM
is a mirror without Git metadata. To fetch changes pushed to
GitHub and then update the desktop:

```bash
git pull --ff-only                 # from the repository root on the host
bash scripts/sync-labs.sh          # sends the labs to the VM without deleting extra files
```

Files modified in the local repository must be committed or stashed
before `git pull`. The sync updates files with the same name in the
VM; finish or save your work in an exercise before running it.
To force an exact mirror (deletes extra files in the VM):

```bash
bash scripts/sync-labs.sh --prune
```

## SSH and nodes

```bash
# From the host
bash scripts/ssh-base.sh
bash scripts/ssh-base.sh 'kubectl get nodes -o wide'

# From the desktop (terminal)
ssh node01
ssh node02
sudo -n true   # passwordless sudo for node-level tasks
```

`vagrant ssh cp1` still works as `vagrant`; to switch to
the desktop user: `sudo -iu candidate`.

## Desktop screenshot

```bash
bash scripts/screenshot-desktop.sh /tmp/cka-desktop.png
```

Useful for comparing the rendering with the official ExamUI screenshots.

## Re-provisioning without breaking the cluster

```bash
# Reinstall the assets, the desktop, the ExamUI and the labs from the host
vagrant provision cp1 --provision-with desktop-assets,desktop,desktop-config,exam-console-files,exam-console,labs-files,labs

# Or only part of it, for example the desktop config or the ExamUI
vagrant provision cp1 --provision-with desktop-assets,desktop-config
vagrant provision cp1 --provision-with exam-console-files,exam-console

# Check the status
vagrant ssh cp1 -c 'kubectl get nodes -o wide'
```

The provisioner names are defined in the [Vagrantfile](Vagrantfile). The labs
repo in the VM is more easily updated with `bash scripts/sync-labs.sh`.

After a configuration or password change, `systemctl enable
--now` does not restart an already active service:

```bash
vagrant ssh cp1 -c 'sudo systemctl restart exam-desktop exam-vnc exam-novnc exam-console'
```

Full rebuild (destructive):

```bash
vagrant destroy -f
vagrant up
```

If you change `CKA_DESKTOP_PASSWORD` or `CKA_VNC_PASSWORD` afterwards,
re-provision `candidate`, `desktop` and `exam-console` (the first updates
the account password, the other two update the VNC password).

## Troubleshooting

```bash
vagrant ssh cp1 -c 'systemctl status exam-xvfb exam-desktop exam-vnc exam-novnc exam-console xrdp'
vagrant ssh cp1 -c 'journalctl -u exam-desktop -u exam-console -n 100 --no-pager'
```

- **ExamUI unreachable**: check `exam-console` on port 8080 and the
  host's browser. `curl http://192.168.56.10:8080/healthz` must return
  `ok`.
- **Black desktop / no VNC**: check `exam-xvfb`, `exam-desktop`,
  `exam-vnc` and `exam-novnc`. The session is on `DISPLAY=:1`.
- **Firefox does not open from a link**: the `exam-console` service runs
  as `candidate` with `DISPLAY=:1`; check that Firefox is installed.
- **VSCodium shows a black window**: the `cka-codium` wrapper forces
  software rendering (no GPU under Xvfb). Relaunch it via `cka-codium` rather
  than `codium`.
- **VSCodium/Firefox refuse to start (directories not accessible)**:
  the Xvfb session uses a dedicated runtime directory `/run/cka-desktop`
  (logind removes `/run/user/<uid>` when an SSH/RDP session ends).
  Run `bash scripts/desktop-diagnostics.sh` and paste the output for
  diagnosis.
- **B06/D14 fail on worker SSH**: check
  `ssh node01 'sudo -n true'` from the desktop terminal.
- **The `kubeconfig` at the root is stale** after a rebuild; regenerate it
  if you use `kubectl` from the host:
  `vagrant ssh cp1 -c 'sudo cat /etc/kubernetes/admin.conf' > kubeconfig`.

The local ExamUI is a training reproduction, not the official
exam interface. The real Remote Desktop uses a US keyboard and a browser restricted
to allowed resources; this lab favors a freely usable Firefox.
