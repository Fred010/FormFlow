FROM node:20-alpine AS builder
WORKDIR /app

# Copy dependency manifests first for Docker layer caching
COPY package*.json ./
RUN npm ci

COPY tsconfig.json ./
COPY src ./src
RUN npm run build

FROM node:20-alpine AS runner
WORKDIR /app
ENV NODE_ENV=production

COPY package*.json ./
# skip dev dependencies to keep final image small
RUN npm ci --omit=dev && npm cache clean --force

COPY --from=builder /app/dist ./dist

# Using node as non-root user for container security
USER node

EXPOSE 4000
CMD ["node", "dist/index.js"]