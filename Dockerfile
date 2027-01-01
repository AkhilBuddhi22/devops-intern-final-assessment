FROM nginx:1.28-alpine

ARG BUILD_ID=local
ARG ASSESSMENT_DATE=2026-10-29
ARG DISPLAY_NAME="Akhil Buddhi"

LABEL org.opencontainers.image.title="DevOps Intern NGINX Assessment" \
      org.opencontainers.image.description="Static NGINX app deployed with Nomad" \
      org.opencontainers.image.revision="${BUILD_ID}"

COPY index.html /usr/share/nginx/html/index.html

RUN sed -i \
    -e "s|__DISPLAY_NAME__|${DISPLAY_NAME}|g" \
    -e "s|__ASSESSMENT_DATE__|${ASSESSMENT_DATE}|g" \
    -e "s|__BUILD_ID__|${BUILD_ID}|g" \
    /usr/share/nginx/html/index.html

EXPOSE 80
