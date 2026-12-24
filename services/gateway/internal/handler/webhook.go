package handler

import (
	"encoding/json"
	"io"
	"net/http"

	"github.com/EthanShen10086/voxera-kit/observability/logger"

	"github.com/EthanShen10086/msgguard/pkg/adapters/appstore"
	"github.com/EthanShen10086/msgguard/pkg/ports"
)

const maxWebhookBody = 1 << 20

// WebhookHandler processes App Store Server Notifications V2.
type WebhookHandler struct {
	log      logger.Logger
	store    ports.SubscriptionStore
	verifier *appstore.Verifier
}

func NewWebhookHandler(log logger.Logger, store ports.SubscriptionStore, verifier *appstore.Verifier) *WebhookHandler {
	return &WebhookHandler{log: log, store: store, verifier: verifier}
}

type appStoreNotification struct {
	SignedPayload string `json:"signedPayload"`
}

// AppStore handles POST /api/v1/webhooks/appstore
func (h *WebhookHandler) AppStore(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	r.Body = http.MaxBytesReader(w, r.Body, maxWebhookBody)
	body, err := io.ReadAll(r.Body)
	if err != nil {
		http.Error(w, "invalid body", http.StatusBadRequest)
		return
	}
	var note appStoreNotification
	if err := json.Unmarshal(body, &note); err != nil || note.SignedPayload == "" {
		http.Error(w, "signedPayload required", http.StatusBadRequest)
		return
	}
	if h.verifier == nil {
		http.Error(w, "verifier unavailable", http.StatusServiceUnavailable)
		return
	}
	result, err := h.verifier.VerifySignedTransaction(note.SignedPayload, "com.ethanshen.msgguard.pro.monthly")
	if err != nil {
		http.Error(w, "invalid signed payload", http.StatusBadRequest)
		return
	}
	h.log.Info("appstore webhook",
		logger.Field{Key: "transaction_id", Value: result.TransactionID},
		logger.Field{Key: "product_id", Value: result.ProductID},
	)
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write([]byte(`{"status":"accepted"}`))
}
