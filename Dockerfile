FROM node:24-alpine@sha256:0b019592717d952c939500c73f855a8441f7b6d0b9ad4b4cdcaf086c7de477c4 AS dependencies

WORKDIR /app

COPY package.json package-lock.json ./

RUN npm ci --omit=dev \
    && npm cache clean --force


FROM node:24-alpine@sha256:0b019592717d952c939500c73f855a8441f7b6d0b9ad4b4cdcaf086c7de477c4 AS runtime

ENV NODE_ENV=production \
    PORT=3000

WORKDIR /app

ARG APP_VERSION=1.0.0

ENV APP_VERSION=${APP_VERSION}

COPY --from=dependencies --chown=root:root \
    /app/node_modules ./node_modules

COPY --chown=root:root package.json ./
COPY --chown=root:root src/ ./src/

RUN rm -rf /usr/local/lib/node_modules/npm \
           /usr/local/lib/node_modules/corepack \
           /opt/yarn-* \
    && rm -f /usr/local/bin/npm \
             /usr/local/bin/npx \
             /usr/local/bin/corepack \
             /usr/local/bin/yarn \
             /usr/local/bin/yarnpkg
      
USER 1000:1000

EXPOSE 3000

STOPSIGNAL SIGTERM

CMD ["node", "src/app.js"]