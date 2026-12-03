# Cloud tools

Installed by the `cloud_tools` section (on by default): `gcloud`,
`gke-gcloud-auth-plugin`, `kubectl`, `helm` and `tfenv`. Each one is linked
into a bin dir that every shell has on PATH, not just interactive zsh, so
scripts and kubectl's credential plugin lookup can find them.

| Platform | Where the tools come from |
|----------|---------------------------|
| macOS | Homebrew (`gcloud-cli` cask, `kubernetes-cli`, `helm`, `tfenv`); the plugin via `gcloud components` |
| Debian / Ubuntu, RHEL-compatible | Google's apt / yum repo (gcloud, plugin, kubectl); helm via the official `get-helm-4` script |
| Fedora, Arch | Google's SDK tarball in `~/google-cloud-sdk`; kubectl from gcloud components (Fedora) or pacman (Arch) |
| All Linux | tfenv cloned to `~/.tfenv`, linked into `~/.local/bin` |

## gcloud

| Command | Action |
|---------|--------|
| `gcloud config list` | Show the active account, project and region |
| `gcloud config set project <id>` | Switch project |
| `gcloud config configurations list` | List named configurations |
| `gcloud container clusters list` | List GKE clusters in the project |
| `gcloud container clusters get-credentials <name> --location <region-or-zone>` | Add a cluster to your kubeconfig |
| `gcloud components list` | Show installed components |
| `gcloud auth application-default set-quota-project <id>` | Set the project that API quota is billed to |

On macOS the SDK root is `$(brew --prefix)/share/google-cloud-sdk`; gcloud
updates itself in place there.

## kubectl

| Command | Action |
|---------|--------|
| `kubectl config get-contexts` | List clusters you have credentials for |
| `kubectl config current-context` | Show the active one |
| `kubectl config use-context <name>` | Switch |

GKE contexts need `gke-gcloud-auth-plugin` on PATH; `./setup.sh --verify --only
cloud_tools` checks that it is.

## helm

| Command | Action |
|---------|--------|
| `helm list` | List releases in the current namespace |
| `helm repo add <name> <url>` / `helm repo update` | Manage chart repos |
| `helm template <release> <chart>` | Render a chart locally without installing |
| `helm install` / `helm upgrade` / `helm uninstall` | Manage a release |

## tfenv (Terraform versions)

| Command | Action |
|---------|--------|
| `tfenv list-remote` | Versions available to install |
| `tfenv install <version>` | Install one |
| `tfenv use <version>` | Switch to it |
| `tfenv list` | Installed versions |
| `tfenv pin` | Write the active version to `./.terraform-version` |
| `tfenv uninstall <version>` | Remove one |

A `.terraform-version` file in a repo makes tfenv pick that version there.
