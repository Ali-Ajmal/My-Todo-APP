FROM node:20-alpine

WORKDIR /app

COPY package*.json ./
RUN npm install --omit=dev

COPY src ./src

# Amazon DocumentDB CA bundle (needed for TLS connections to the cluster)
ADD https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem /app/certs/global-bundle.pem

ENV NODE_ENV=production \
    PORT=5000 \
    DB_TLS_CA_FILE=/app/certs/global-bundle.pem

EXPOSE 5000
USER node
CMD ["node", "src/server.js"]
