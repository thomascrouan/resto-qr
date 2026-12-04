FROM mcr.microsoft.com/devcontainers/javascript-node:24-bookworm

RUN npm install -g pnpm@10

RUN apt-get update && apt-get install -y --no-install-recommends postgresql-client \
    && rm -rf /var/lib/apt/lists/*

RUN mkdir -p /home/node/.claude /home/node/.config/gh \
    && chown -R node:node /home/node/.claude /home/node/.config
