# This is a multi-stage build to optimize image size.

# 1) First, we build the base image to have it cached on rebuilds.
# See https://nodejs.org/en/about/releases/ for a release support roadmap.
# Prefer even version numbers, they have active long-term support.
FROM node:22 AS base

# Create app directory
WORKDIR /usr/app

# Cache necessary files for npm install
COPY package.json .
COPY package-lock.json .

# 2) Now we create a new image in which we install dependencies necessary for building our app.
#    This will create a lot of clutter that we don't want to include in our final image to push.
FROM base AS buildenv
RUN apt-get update && apt-get install -y --no-install-recommends \
  ca-certificates \
  g++ \
  build-essential \
  make \
  gnupg2 \
  dumb-init \
  && apt-get clean \
  && rm -rf /var/lib/apt/lists/*

RUN npm set progress=false && npm config set depth 0
# Argo supplies the Verdaccio npmrc. Local builds can omit the secret.
# Limit concurrent metadata requests to the shared registry.
# Run dependency lifecycle scripts only after the registry token is unmounted.
RUN --mount=type=secret,id=npmrc,target=/root/.npmrc \
    --mount=type=cache,id=wheelmap-frontend-npm-v1,target=/root/.npm \
    npm ci --maxsockets=4 --prefer-offline --ignore-scripts
RUN --mount=type=secret,id=npmrc,target=/root/.npmrc \
    --mount=type=cache,id=wheelmap-frontend-npm-v1,target=/root/.npm \
    npm i --maxsockets=4 --ignore-scripts @next/swc-linux-x64-gnu
RUN npm rebuild
COPY . .
RUN touch .env && NODE_ENV=production npm run build && npm prune --production && rm -rf ./node_modules/.cache

# run linters, setup and tests
# FROM buildenv AS test
# COPY . .
# RUN  npm run lint && npm run setup && npm run test

# 3) The build is done! Now we create a third image, based on the base image from the beginning.
#    In this third image, we extract only the minimal necessary set of files to run the app. The
#    result is what we will push to the registry.

FROM base AS release

RUN apt-get update && apt-get install -y --no-install-recommends \
  dumb-init \
  && apt-get clean \
  && rm -rf /var/lib/apt/lists/*

# The node images ship an unprivileged "node" user (uid/gid 1000). WORKDIR created
# /usr/app as root, so hand the directory itself over as well — otherwise the app
# user cannot create files in its own working directory.
RUN chown node:node /usr/app

# copy production node_modules to /usr/app
# Ownership is set during COPY rather than via a later "chown -R", which would
# duplicate every copied file (notably node_modules) into an extra image layer.

COPY --from=buildenv --chown=node:node /usr/app/package.json .
COPY --from=buildenv --chown=node:node /usr/app/.env .
COPY --from=buildenv --chown=node:node /usr/app/dist ./dist
COPY --from=buildenv --chown=node:node /usr/app/public ./public
COPY --from=buildenv --chown=node:node /usr/app/node_modules ./node_modules
COPY --from=buildenv --chown=node:node /usr/app/tests ./tests
COPY --from=buildenv --chown=node:node /usr/app/run_tests.sh ./run_tests.sh

# Drop root: everything above needs write access only under /usr/app.
USER node

EXPOSE 3000

# Runs "/usr/bin/dumb-init -- /my/script --with --args"
ENTRYPOINT ["/usr/bin/dumb-init", "--"]

# or if you use --rewrite or other cli flags
# ENTRYPOINT ["dumb-init", "--rewrite", "2:3", "--"]

CMD ["npm", "run", "start"]
