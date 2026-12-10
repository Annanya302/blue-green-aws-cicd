# Base image: official Node.js on a small Alpine Linux
FROM node:24-alpine

# Run in production mode (Express skips development-only behaviour)
ENV NODE_ENV=production

# All following commands run inside /app in the image
WORKDIR /app

# Copy ONLY the dependency files first, so Docker can cache this layer
COPY package.json package-lock.json ./

# Install exactly what package-lock.json says, without dev dependencies
RUN npm ci --omit=dev

# Now copy the application code
COPY server.js ./

# Do not run as root inside the container; the "node" user ships with the image
USER node

# Documentation only: the app listens on 3000
EXPOSE 3000

# Docker itself will mark the container healthy/unhealthy using /health
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD wget -qO- http://127.0.0.1:3000/health || exit 1

# The command that starts the app
CMD ["node", "server.js"]