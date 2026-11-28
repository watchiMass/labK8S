#!/usr/bin/env bash
# Prepares the scenario for the "Certificate lifecycle" exercise.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/common.sh"

require_kubeadm_control_plane
need_root_or_sudo
need_cmd openssl "Install the openssl package."
need_cmd kubectl "kubectl is required for this exercise."

PKI=/etc/kubernetes/pki
MANIFESTS=/etc/kubernetes/manifests
BACKUP_DIR="$SCRIPT_DIR/pki"
CA_FILE="$SCRIPT_DIR/ca.sha256"

APISERVER_CRT="$PKI/apiserver.crt"
APISERVER_KEY="$PKI/apiserver.key"
ETCD_CRT="$PKI/etcd/server.crt"
ETCD_KEY="$PKI/etcd/server.key"
CA_CRT="$PKI/ca.crt"
CA_KEY="$PKI/ca.key"
ETCD_CA_CRT="$PKI/etcd/ca.crt"
ETCD_CA_KEY="$PKI/etcd/ca.key"

APISERVER_MANIFEST="$MANIFESTS/kube-apiserver.yaml"
ETCD_MANIFEST="$MANIFESTS/etcd.yaml"
APISERVER_STASH="/etc/kubernetes/.kube-apiserver.yaml.cka"
ETCD_STASH="/etc/kubernetes/.etcd.yaml.cka"

# --- helpers ---------------------------------------------------------------

recover_stashed_manifests() {
  if [[ -f "$ETCD_STASH" && ! -f "$ETCD_MANIFEST" ]]; then
    $SUDO mv "$ETCD_STASH" "$ETCD_MANIFEST"
  fi
  if [[ -f "$APISERVER_STASH" && ! -f "$APISERVER_MANIFEST" ]]; then
    $SUDO mv "$APISERVER_STASH" "$APISERVER_MANIFEST"
  fi
}

wait_for_api() {
  local timeout="$1"
  local end=$((SECONDS + timeout))
  while (( SECONDS < end )); do
    if kubectl get --raw=/readyz >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  return 1
}

# Stops kube-apiserver and etcd by moving their manifests out of the directory
# watched by the kubelet, then restores them so fresh containers load the new
# certificates. An mtime-only change (touch) is not enough: a static Pod's
# identity is derived from the manifest content, so the kubelet would keep the
# existing containers running.
restart_static_pods() {
  local end

  if [[ ! -f "$APISERVER_MANIFEST" || ! -f "$ETCD_MANIFEST" ]]; then
    die "Static Pod manifests are missing under $MANIFESTS."
  fi

  info "Stopping the kube-apiserver and etcd static Pods..."
  $SUDO mv "$ETCD_MANIFEST" "$ETCD_STASH"
  $SUDO mv "$APISERVER_MANIFEST" "$APISERVER_STASH"

  # Give the kubelet time to observe the removal and stop the containers.
  sleep 5
  if command -v pgrep >/dev/null 2>&1; then
    end=$((SECONDS + 60))
    while (( SECONDS < end )); do
      if ! $SUDO pgrep -x etcd >/dev/null 2>&1 \
        && ! $SUDO pgrep -x kube-apiserver >/dev/null 2>&1; then
        break
      fi
      sleep 1
    done
  else
    sleep 10
  fi
  sleep 2

  info "Starting etcd, then kube-apiserver..."
  $SUDO mv "$ETCD_STASH" "$ETCD_MANIFEST"
  sleep 3
  $SUDO mv "$APISERVER_STASH" "$APISERVER_MANIFEST"

  if [[ ! -f "$ETCD_MANIFEST" || ! -f "$APISERVER_MANIFEST" ]]; then
    die "Failed to restore the static Pod manifests."
  fi
}

extract_cn() {
  local crt="$1"
  $SUDO openssl x509 -in "$crt" -noout -subject -nameopt multiline 2>/dev/null \
    | sed -n 's/^[[:space:]]*commonName[[:space:]]*=[[:space:]]*//p' \
    | head -n1
}

extract_sans() {
  local crt="$1"
  # Join wrapped output first, then normalise "IP Address:" to "IP:". This
  # keeps working even if OpenSSL breaks the list across several lines.
  $SUDO openssl x509 -in "$crt" -noout -ext subjectAltName 2>/dev/null \
    | sed -n '2,$p' \
    | tr '\n' ' ' \
    | sed -E 's/IP[[:space:]]+Address:/IP:/g' \
    | tr -d '[:space:]' \
    | sed -E 's/,$//'
}

# Issues a new certificate for $crt/$key using the existing private key, the
# same CN and SANs, and the given CA. The certificate is valid for 2 days.
renew_certificate() {
  local label="$1" crt="$2" key="$3" ca_crt="$4" ca_key="$5"
  local cn sans serial tmp csr ext newcrt owner mode

  if [[ ! -f "$crt" || ! -f "$key" || ! -f "$ca_crt" || ! -f "$ca_key" ]]; then
    die "Missing file(s) required to renew the $label certificate."
  fi

  cn=$(extract_cn "$crt")
  sans=$(extract_sans "$crt")
  if [[ -z "$cn" ]]; then
    die "Could not extract the CN from $crt."
  fi
  if [[ -z "$sans" || "$sans" != *:* ]]; then
    die "Could not extract the subjectAltName list from $crt."
  fi

  tmp=$(mktemp -d)
  csr="$tmp/cert.csr"
  ext="$tmp/cert.ext"
  newcrt="$tmp/cert.crt"
  serial="0x$(openssl rand -hex 16)"

  printf 'subjectAltName=%s\n' "$sans" > "$ext"
  # kubeadm certs renew reads the existing EKU list; a serving certificate
  # without EKU makes "kubeadm certs renew" fail with "must specify at least
  # one ExtKeyUsage". Keep serverAuth, which is what both certs need.
  printf 'extendedKeyUsage=serverAuth\n' >> "$ext"

  if ! $SUDO openssl req -new -batch -key "$key" -subj "/CN=$cn" -out "$csr" \
      >/dev/null 2>&1; then
    $SUDO rm -rf "$tmp"
    die "Could not create the CSR for the $label certificate."
  fi

  if ! $SUDO openssl x509 -req -in "$csr" \
      -CA "$ca_crt" -CAkey "$ca_key" \
      -set_serial "$serial" \
      -days 2 -extfile "$ext" -out "$newcrt" >/dev/null 2>&1; then
    $SUDO rm -rf "$tmp"
    die "Could not sign the $label certificate with $ca_crt."
  fi

  if ! $SUDO openssl verify -CAfile "$ca_crt" "$newcrt" >/dev/null 2>&1; then
    $SUDO rm -rf "$tmp"
    die "The newly issued $label certificate does not verify against $ca_crt."
  fi

  owner=$($SUDO stat -c '%u:%g' "$crt")
  mode=$($SUDO stat -c '%a' "$crt")

  $SUDO cp "$newcrt" "$crt"
  $SUDO chown "$owner" "$crt"
  $SUDO chmod "$mode" "$crt"
  $SUDO rm -rf "$tmp"

  info "$label certificate renewed (CN=$cn, 2 days, same CA)."
}

# --- preflight -------------------------------------------------------------

for f in "$APISERVER_CRT" "$APISERVER_KEY" "$ETCD_CRT" "$ETCD_KEY" \
         "$CA_CRT" "$CA_KEY" "$ETCD_CA_CRT" "$ETCD_CA_KEY"; do
  if [[ ! -f "$f" ]]; then
    die "Required file not found: $f"
  fi
done

recover_stashed_manifests

if [[ -d "$BACKUP_DIR" ]]; then
  info "Restoring a previous certificate backup before preparing a fresh scenario..."
  if [[ -f "$BACKUP_DIR/apiserver.crt" ]]; then
    $SUDO cp "$BACKUP_DIR/apiserver.crt" "$APISERVER_CRT"
  fi
  if [[ -f "$BACKUP_DIR/apiserver.key" ]]; then
    $SUDO cp "$BACKUP_DIR/apiserver.key" "$APISERVER_KEY"
  fi
  if [[ -f "$BACKUP_DIR/etcd/server.crt" ]]; then
    $SUDO cp "$BACKUP_DIR/etcd/server.crt" "$ETCD_CRT"
  fi
  if [[ -f "$BACKUP_DIR/etcd/server.key" ]]; then
    $SUDO cp "$BACKUP_DIR/etcd/server.key" "$ETCD_KEY"
  fi
  restart_static_pods
  if wait_for_api 180; then
    info "API recovered from the previous backup."
  else
    warn "API did not become ready within 180 s after restoring the previous backup."
  fi
fi

need_kubectl

# --- pristine backup -------------------------------------------------------

$SUDO rm -rf "$BACKUP_DIR"
mkdir -p "$BACKUP_DIR/etcd"

info "Backing up the current certificates to $BACKUP_DIR..."
$SUDO cp "$APISERVER_CRT" "$BACKUP_DIR/apiserver.crt"
$SUDO cp "$APISERVER_KEY" "$BACKUP_DIR/apiserver.key"
$SUDO cp "$ETCD_CRT" "$BACKUP_DIR/etcd/server.crt"
$SUDO cp "$ETCD_KEY" "$BACKUP_DIR/etcd/server.key"
$SUDO chown -R "$(id -u):$(id -g)" "$BACKUP_DIR"

info "Recording the CA fingerprints in $CA_FILE..."
ca_fp=$($SUDO openssl x509 -in "$CA_CRT" -noout -fingerprint -sha256 \
  | sed 's/^[^=]*=//')
etcd_ca_fp=$($SUDO openssl x509 -in "$ETCD_CA_CRT" -noout -fingerprint -sha256 \
  | sed 's/^[^=]*=//')
printf '%s\n%s\n' "$ca_fp" "$etcd_ca_fp" > "$CA_FILE"

# --- fault injection -------------------------------------------------------

info "Generating replacement certificates valid for 2 days..."
renew_certificate "kube-apiserver" "$APISERVER_CRT" "$APISERVER_KEY" \
  "$CA_CRT" "$CA_KEY"
renew_certificate "etcd server" "$ETCD_CRT" "$ETCD_KEY" \
  "$ETCD_CA_CRT" "$ETCD_CA_KEY"

info "Restarting the control-plane static Pods so they load the new certificates..."
restart_static_pods
if ! wait_for_api 240; then
  die "The API did not become ready after restarting the static Pods."
fi

info "New certificate expiry:"
$SUDO openssl x509 -in "$APISERVER_CRT" -noout -enddate | sed 's/^/    /'
$SUDO openssl x509 -in "$ETCD_CRT" -noout -enddate | sed 's/^/    /'

info "Scenario ready. The kube-apiserver and etcd server certificates now expire in 48 hours."
