#!/usr/bin/env bash
# KubeScan CLI installer
# Usage: curl -sSL https://raw.githubusercontent.com/kubescan-com/kubescan-downloads/main/install.sh | bash
set -euo pipefail

REPO="kubescan-com/kubescan-downloads"
INSTALL_DIR="${KUBESCAN_INSTALL_DIR:-/usr/local/bin}"
BINARY_NAME="kubescan"

detect_platform() {
  local os arch
  os="$(uname -s | tr '[:upper:]' '[:lower:]')"
  arch="$(uname -m)"

  case "$os" in
    linux)  os="linux" ;;
    darwin) os="darwin" ;;
    *)
      echo "Unsupported OS: $os" >&2
      exit 1
      ;;
  esac

  case "$arch" in
    x86_64|amd64)  arch="amd64" ;;
    aarch64|arm64) arch="arm64" ;;
    *)
      echo "Unsupported architecture: $arch" >&2
      exit 1
      ;;
  esac

  echo "${os}-${arch}"
}

get_latest_version() {
  if command -v curl >/dev/null 2>&1; then
    curl -sSL "https://api.github.com/repos/${REPO}/releases/latest" | grep '"tag_name"' | sed -E 's/.*"([^"]+)".*/\1/'
  elif command -v wget >/dev/null 2>&1; then
    wget -qO- "https://api.github.com/repos/${REPO}/releases/latest" | grep '"tag_name"' | sed -E 's/.*"([^"]+)".*/\1/'
  else
    echo "Neither curl nor wget found. Please install one." >&2
    exit 1
  fi
}

download() {
  local url="$1" dest="$2"
  if command -v curl >/dev/null 2>&1; then
    curl -sSL -o "$dest" "$url"
  else
    wget -qO "$dest" "$url"
  fi
}

main() {
  local version="${KUBESCAN_VERSION:-}"
  local platform
  platform="$(detect_platform)"

  if [ -z "$version" ]; then
    echo "Detecting latest KubeScan release..."
    version="$(get_latest_version)"
    if [ -z "$version" ]; then
      echo "No public KubeScan release found." >&2
      echo "Set KUBESCAN_VERSION manually or check https://github.com/${REPO}/releases" >&2
      exit 1
    fi
  fi

  local artifact="${BINARY_NAME}-${platform}"
  local url="https://github.com/${REPO}/releases/download/${version}/${artifact}"

  echo "Downloading KubeScan ${version} for ${platform}..."
  # Deliberately NOT `local`. An EXIT trap runs after the function has
  # returned, so a local variable is out of scope by the time the trap
  # expands it — and under `set -u` that is a fatal "tmpdir: unbound
  # variable" printed after a successful install, which is what v0.1.91
  # shipped. Writing "${tmpdir:-}" silences the error but leaves the trap
  # running `rm -rf ""`, so the directory leaks instead. A global is the
  # only form where the trap both runs and removes the right thing.
  KUBESCAN_TMPDIR="$(mktemp -d)"
  trap 'rm -rf "${KUBESCAN_TMPDIR:-}"' EXIT
  local tmpdir="$KUBESCAN_TMPDIR"

  if ! download "$url" "${tmpdir}/${BINARY_NAME}"; then
    echo "No public KubeScan release found for ${version} (${platform})." >&2
    echo "Check https://github.com/${REPO}/releases" >&2
    exit 1
  fi
  chmod +x "${tmpdir}/${BINARY_NAME}"

  # Verify the binary runs
  if ! "${tmpdir}/${BINARY_NAME}" version >/dev/null 2>&1; then
    echo "Downloaded binary failed verification." >&2
    exit 1
  fi

  echo "Installing to ${INSTALL_DIR}/${BINARY_NAME}..."
  if [ -w "$INSTALL_DIR" ]; then
    mv "${tmpdir}/${BINARY_NAME}" "${INSTALL_DIR}/${BINARY_NAME}"
  else
    sudo mv "${tmpdir}/${BINARY_NAME}" "${INSTALL_DIR}/${BINARY_NAME}"
  fi

  echo ""
  echo "KubeScan ${version} installed successfully!"
  echo ""
  echo "Get started:"
  echo "  kubescan install --cluster-id my-cluster"
  echo "  kubescan status"
  echo "  kubescan doctor"
}

main "$@"
