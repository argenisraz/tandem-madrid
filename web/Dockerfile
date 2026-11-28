# Local development only: in the cloud these static files go to Blob Storage.
FROM nginxinc/nginx-unprivileged:1.27-alpine
COPY index.html app.js style.css config.js /usr/share/nginx/html/
EXPOSE 8080
