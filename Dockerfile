# CloudScale web app: a static page served by nginx
FROM nginx:alpine

# Replace the default nginx page with our app
COPY index.html /usr/share/nginx/html/index.html

# nginx listens on port 80
EXPOSE 80

CMD ["nginx", "-g", "daemon off;"]
