ARG GO_VERSION=1.27.3

FROM golang:${GO_VERSION}-alpine AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -o /out/api ./cmd/api \
 && CGO_ENABLED=0 go build -o /out/createadmin ./cmd/createadmin \
 && CGO_ENABLED=0 go build -o /out/seeddemo ./cmd/seeddemo

FROM alpine:3.20
RUN adduser -D -u 10001 appuser && apk add --no-cache ca-certificates tzdata
USER appuser
COPY --from=build /out/api /usr/local/bin/api
COPY --from=build /out/createadmin /usr/local/bin/createadmin
COPY --from=build /out/seeddemo /usr/local/bin/seeddemo
EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/api"]
