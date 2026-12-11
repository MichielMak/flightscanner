# Docker Hardened Images (dhi.io): pulling needs `docker login dhi.io` with a Docker Hub account.
# The -dev variant has a shell and npm for building; the runtime variant has neither.
FROM dhi.io/node:22-alpine3.24-dev@sha256:3400d0dafe6f2d7c5570c7c8212c507debf5852ec51c5d1fe0f8821bbcbf78bc AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
RUN npm test && npm run build

# Production dependencies and the data dir, prepared here because the runtime image has no shell.
FROM dhi.io/node:22-alpine3.24-dev@sha256:3400d0dafe6f2d7c5570c7c8212c507debf5852ec51c5d1fe0f8821bbcbf78bc AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && mkdir -p /data

# Runs as uid 1000, the same uid as `node` in the old node:alpine image, so existing /data volumes keep working.
FROM dhi.io/node:22-alpine3.24@sha256:23ceb2691fe5c0f52c3f429455db2dd3581ee560693cb83835e564da66945608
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
