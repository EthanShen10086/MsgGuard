// Feedback service stub — production traffic handled by gateway.
package main

import (
	"log"
	"net/http"
	"os"

	"github.com/EthanShen10086/msgguard/pkg/httpserver"
)

func main() {
	mux := http.NewServeMux()
	httpserver.RegisterHealth(mux)
	port := os.Getenv("PORT")
	if port == "" {
		port = "8084"
	}
	if err := httpserver.ListenAndServe(&http.Server{Addr: ":" + port, Handler: httpserver.Recover(mux)}); err != nil {
		log.Fatal(err)
	}
}
