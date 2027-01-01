# ---------- Build stage ----------
# Same version as .github/actions/setup-flutter/action.yml.
FROM ghcr.io/cirruslabs/flutter:3.47.0 AS build
WORKDIR /app

# Packages are only downloaded again when the lockfile changes.
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get --enforce-lockfile

COPY . .

# The anon key is public by design: it is part of every web build, and row level
# security decides what it can reach. Never pass the service role key here.
ARG SUPABASE_URL
ARG SUPABASE_ANON_KEY
RUN test -n "$SUPABASE_URL" && test -n "$SUPABASE_ANON_KEY" \
  || { echo "SUPABASE_URL and SUPABASE_ANON_KEY are required" >&2; exit 1; }
RUN flutter build web --release --pwa-strategy=none \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY"

# ---------- Run stage ----------
# Runs as an unprivileged user, so it listens on 8080 instead of 80.
FROM nginxinc/nginx-unprivileged:stable-alpine

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/build/web /usr/share/nginx/html

EXPOSE 8080
