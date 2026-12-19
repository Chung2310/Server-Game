FROM node:24-bookworm-slim AS godot
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates unzip
RUN curl -fsSL --retry 3 https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip -o godot.zip \
 && echo "df6cc1aa1dab73ae61bfe9607a4cbcd8e9d8312f1c2792bc7234c2c3bb3b8893  godot.zip" | sha256sum -c - \
 && unzip godot.zip && install Godot_v4.8-stable_linux.x86_64 /usr/local/bin/godot

FROM node:24-bookworm-slim
COPY --from=godot /usr/local/bin/godot /usr/local/bin/
WORKDIR /app
COPY server/db/package*.json server/db/
RUN npm ci --omit=dev --prefix server/db
COPY project.godot ./
COPY scripts/ scripts/
COPY server/ server/
USER node
RUN godot --headless --version
CMD ["godot","--headless","--script","server/main.gd","--","--bind=0.0.0.0","--port=24580"]
