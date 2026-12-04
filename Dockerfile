FROM node:24-bookworm

RUN npm install -g pnpm@10

RUN apt-get update && apt-get install -y --no-install-recommends postgresql-client \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
