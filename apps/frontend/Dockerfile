# ---------- Etapa 1: preparar los estáticos (minificado básico + versión) ----------
FROM alpine:3.21 AS build
ARG APP_VERSION=dev
WORKDIR /site
COPY public/ ./
# Quita comentarios de línea en app.js y añade la versión como meta
RUN sed -i '/^\s*\/\//d' app.js \
 && sed -i "s#<title>Andes Market</title>#<title>Andes Market</title><meta name=\"version\" content=\"${APP_VERSION}\">#" index.html

# ---------- Etapa 2: Nginx sin root (escucha en 8080, uid 101) ----------
FROM nginxinc/nginx-unprivileged:1.27-alpine AS runtime
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /site/ /usr/share/nginx/html/
USER 101
EXPOSE 8080
