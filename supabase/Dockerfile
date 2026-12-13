# syntax=docker/dockerfile:1.7
# Supabase CLI with this repository's database schema and functions baked in.
# By default it runs the same steps as the "Set up Supabase" GitHub workflow
# against your hosted project:
#
#   docker build -t agentos-supabase supabase
#   docker run --rm --env-file .env agentos-supabase            # deploy + checks
#   docker run --rm --env-file .env agentos-supabase check      # checks only
#   docker run --rm --env-file .env agentos-supabase supabase ...  # any CLI command
#
# Needs SUPABASE_ACCESS_TOKEN, SUPABASE_PROJECT_REF, SUPABASE_DB_PASSWORD, INGEST_TOKEN.

# buildpack-deps:*-curl has bash, curl and CA certificates, so the build needs
# no package manager (only GitHub release downloads).
FROM buildpack-deps:bookworm-curl
# Pinned like the workflow: CLI 3 changed how commands pick the remote project.
ARG SUPABASE_CLI_VERSION=3.5.0
ARG JQ_VERSION=1.8.1
ARG TARGETARCH

# Behind a TLS-inspecting proxy? Pass its CA: --secret id=extra_ca,src=proxy-ca.crt
RUN --mount=type=secret,id=extra_ca,required=false \
    if [ -s /run/secrets/extra_ca ]; then \
      cp /run/secrets/extra_ca /usr/local/share/ca-certificates/extra-ca.crt && update-ca-certificates; \
    fi

RUN arch="${TARGETARCH:-amd64}" \
 && curl -fsSL "https://github.com/supabase/cli/releases/download/v${SUPABASE_CLI_VERSION}/supabase_linux_${arch}.tar.gz" \
      | tar -xz -C /usr/local/bin supabase \
 && supabase --version \
 && curl -fsSL -o /usr/local/bin/jq "https://github.com/jqlang/jq/releases/download/jq-${JQ_VERSION}/jq-linux-${arch}" \
 && chmod +x /usr/local/bin/jq && jq --version

LABEL org.opencontainers.image.title="Agent OS Supabase setup" \
      org.opencontainers.image.description="Deploys the Agent OS tables and functions to a Supabase project" \
      org.opencontainers.image.source="https://github.com/drgitt/project-brady-bunch"

RUN useradd -m -u 1000 agentos
WORKDIR /work
COPY --chown=agentos config.toml ./supabase/config.toml
COPY --chown=agentos migrations ./supabase/migrations
COPY --chown=agentos functions ./supabase/functions
COPY --chmod=755 docker/entrypoint.sh /usr/local/bin/agentos-supabase
USER agentos
ENTRYPOINT ["agentos-supabase"]
CMD ["deploy"]
