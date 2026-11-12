FROM golang:1-alpine AS build
WORKDIR /src
COPY go.mod ./
COPY *.go ./
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/poluchka-server .

FROM alpine:3
RUN apk add --no-cache ca-certificates \
    && addgroup -g 10001 poluchka \
    && adduser -D -u 10001 -G poluchka poluchka \
    && mkdir -p /data/state /data/backups \
    && chown -R poluchka:poluchka /data \
    && chmod 0700 /data /data/state /data/backups
COPY --from=build /out/poluchka-server /usr/local/bin/poluchka-server
USER 10001:10001
EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/poluchka-server"]
