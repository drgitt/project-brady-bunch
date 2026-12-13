# syntax=docker/dockerfile:1.7
# Agent OS relay (`agentos`) in a container.
#
#   docker build -t agentos-relay relay
#   docker run --rm -e AGENTOS_URL=... -e AGENTOS_TOKEN=... agentos-relay test
#   echo '{"hook_event_name":"Stop"}' | docker run --rm -i -e AGENTOS_URL -e AGENTOS_TOKEN agentos-relay hook claude-code
#
# Settings come from AGENTOS_URL / AGENTOS_TOKEN / AGENTOS_HOST, or from
# /home/node/.agentos/config.json (keep it in a volume; `agentos setup` writes it).

FROM node:22-alpine AS base
WORKDIR /opt/agentos
COPY package.json ./
COPY bin ./bin
COPY src ./src
COPY hermes ./hermes

# `docker build --target test relay` runs the relay's own tests.
FROM base AS test
COPY test ./test
RUN node --test

FROM base AS relay
LABEL org.opencontainers.image.title="Agent OS relay" \
      org.opencontainers.image.description="Forwards AI agent hook events to Agent OS and relays your answers back" \
      org.opencontainers.image.source="https://github.com/drgitt/project-brady-bunch"
# No dependencies: this only links the `agentos` command.
RUN npm install -g --omit=dev --no-audit --no-fund . && npm cache clean --force
USER node
ENV HOME=/home/node
RUN mkdir -p /home/node/.agentos
VOLUME ["/home/node/.agentos"]
ENTRYPOINT ["agentos"]
CMD ["help"]
