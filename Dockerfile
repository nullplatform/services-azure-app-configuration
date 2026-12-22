# syntax=docker/dockerfile:1
# Worker image: the bridge runs the entrypoint on every action. This image adds OpenTofu
# and bakes the service in. No azure-cli: the azurerm provider authenticates from the
# ARM_* environment the worker receives, and nothing in scripts/ shells out to `az`.
FROM public.ecr.aws/nullplatform/scopes/worker-bridge:2.0.9

# OpenTofu, pinned. The scripts need it on PATH.
ARG TOFU_VERSION=1.13.11
ARG TARGETARCH
RUN set -eu; \
    arch="${TARGETARCH:-}"; \
    if [ -z "$arch" ]; then \
      case "$(uname -m)" in \
        x86_64|amd64)  arch=amd64 ;; \
        aarch64|arm64) arch=arm64 ;; \
        *) echo "unsupported architecture: $(uname -m)" >&2; exit 1 ;; \
      esac; \
    fi; \
    curl -fsSL -o /tmp/tofu.tar.gz \
      "https://github.com/opentofu/opentofu/releases/download/v${TOFU_VERSION}/tofu_${TOFU_VERSION}_linux_${arch}.tar.gz"; \
    tar -xzf /tmp/tofu.tar.gz -C /usr/local/bin tofu; \
    rm -f /tmp/tofu.tar.gz; \
    tofu version

# --chown: np chmods the action script in place, and the workflows write tofu state and
# output under $SERVICE_PATH/output, so the tree must belong to the runtime uid.
COPY --chown=10001:10001 . /app/pkg
ENV NP_PACKAGE_NAME=azure-app-configuration \
    NP_SERVICE_PATH=/app/pkg/azure-app-configuration \
    NP_SCOPE_ENTRYPOINT=/app/pkg/azure-app-configuration/entrypoint/entrypoint

# The RUN above ran as root with HOME=/home/app; hand it to the runtime user.
RUN chown -R 10001:10001 /home/app

# Numeric so runAsNonRoot admission can verify it; worker-bridge 2.0.0+ ships this user and a writable HOME.
USER 10001:10001
