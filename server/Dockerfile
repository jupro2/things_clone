FROM golang:1.24-alpine AS builder
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY main.go ./
RUN CGO_ENABLED=0 GOOS=linux go build -trimpath -ldflags="-s -w" -o /out/things-sync-server .

FROM alpine:3.21
RUN apk add --no-cache ca-certificates tzdata
WORKDIR /app
COPY --from=builder /out/things-sync-server /app/things-sync-server
VOLUME ["/data"]
EXPOSE 8787
ENV PORT=8787
ENV DB_PATH=/data/things_sync.db
ENTRYPOINT ["/app/things-sync-server"]
