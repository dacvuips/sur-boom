# Image "bom-web": trang giới thiệu (web/) ở / và bản Web của game (build/web, do tools/client/build_client_update.py
# xuất) ở /play/. Không chứa gói nội dung: các gói đó nằm trên VPS (/opt/bom/client/files), Caddy phát kèm kiểm token.
#   docker build -f docker/web/Dockerfile -t bom-web .      (chạy ở gốc repo, SAU khi build_client_update.py)
FROM nginxinc/nginx-unprivileged:1.27-alpine
COPY --chown=101:101 docker/web/nginx.conf /etc/nginx/conf.d/default.conf
COPY --chown=101:101 web/ /usr/share/nginx/html/site/
COPY --chown=101:101 build/web/ /usr/share/nginx/html/play/
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --retries=3 CMD wget -q -O /dev/null http://127.0.0.1:8080/ || exit 1
