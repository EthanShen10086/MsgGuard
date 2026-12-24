module github.com/EthanShen10086/msgguard/pkg/httpauth

go 1.26.0

toolchain go1.26.12

require (
	github.com/EthanShen10086/voxera-kit/auth v0.0.0
	github.com/coreos/go-oidc/v3 v3.22.0
	golang.org/x/oauth2 v0.38.0
)

require github.com/go-jose/go-jose/v4 v4.1.9 // indirect

replace github.com/EthanShen10086/voxera-kit/auth => ../../../voxera-kit/backend/auth
