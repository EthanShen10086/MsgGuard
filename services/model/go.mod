module github.com/EthanShen10086/msgguard/services/model

go 1.26.0

toolchain go1.26.12

require (
	github.com/EthanShen10086/msgguard/pkg/httpserver v0.0.0
	github.com/EthanShen10086/msgguard/pkg/adapters v0.0.0
	github.com/EthanShen10086/msgguard/pkg/httpauth v0.0.0
	github.com/EthanShen10086/msgguard/pkg/ports v0.0.0
)

replace (
	github.com/EthanShen10086/msgguard/pkg/httpserver => ../../pkg/httpserver
	github.com/EthanShen10086/msgguard/pkg/adapters => ../../pkg/adapters
	github.com/EthanShen10086/msgguard/pkg/httpauth => ../../pkg/httpauth
	github.com/EthanShen10086/msgguard/pkg/ports => ../../pkg/ports
)
