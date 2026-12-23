# Docker Hardened Images (dhi.io): pulling needs `docker login dhi.io` with a Docker Hub account.
# The -dev variant has a shell and npm for building; the runtime variant has neither.
FROM dhi.io/node:22-alpine3.24-dev@sha256:c1b024de9ef15e3c694cb6b27033b97e068db507d0564feff125620197d7cc26 AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
RUN npm test && npm run build

# Production dependencies and the data dir, prepared here because the runtime image has no shell.
FROM dhi.io/node:22-alpine3.24-dev@sha256:c1b024de9ef15e3c694cb6b27033b97e068db507d0564feff125620197d7cc26 AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && mkdir -p /data

# Runs as uid 1000, the same uid as `node` in the old node:alpine image, so existing /data volumes keep working.
FROM dhi.io/node:22-alpine3.24@sha256:75c7d3a1b82101f7b9d7d69b1c654ff5d3cd3c8be48ac660eb406966bb736cd0
WORKDIR /app
ENV NODE_ENV=production PORT=8080 DATA_DIR=/data WEB_ROOT=/app/dist/web
COPY --from=deps /app/package.json ./
COPY --from=deps /app/node_modules ./node_modules
COPY --from=deps --chown=1000:1000 /data /data
COPY --from=build /app/dist ./dist
USER 1000
EXPOSE 8080
VOLUME /data
# No wget or shell in the runtime image, so node does the health check.
HEALTHCHECK --interval=1m --timeout=5s CMD ["node", "-e", "fetch('http://localhost:8080/api/health').then((r) => process.exit(r.ok ? 0 : 1), () => process.exit(1))"]
CMD ["node", "dist/server/index.js"]
