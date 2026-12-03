FROM bitnami/nginx:latest

# index.html is a template, filled in from environment variables by render-page.sh at startup.
# /app is not writable by the nginx user, so the rendered index.html is pre-created writable.
COPY index.html /opt/bitnami/nginx/templates/index.html.template
COPY --chown=1001:0 --chmod=664 index.html /opt/bitnami/nginx/html/index.html
COPY --chmod=755 render-page.sh /opt/bitnami/scripts/nginx/render-page.sh
COPY conf/maintenance_page.conf /opt/bitnami/nginx/conf/server_blocks/

ENTRYPOINT ["/opt/bitnami/scripts/nginx/render-page.sh"]
CMD ["/opt/bitnami/scripts/nginx/run.sh"]
