package appstore

import (
	"encoding/base64"
	"encoding/json"
	"testing"
	"time"
)

func jws(alg, product string, expMs int64) string {
	header, _ := json.Marshal(map[string]string{"alg": alg})
	payload, _ := json.Marshal(map[string]any{
		"productId":     product,
		"transactionId": "tx-1",
		"expiresDate":   expMs,
	})
	enc := base64.RawURLEncoding.EncodeToString
	return enc(header) + "." + enc(payload) + "." + enc([]byte("sig"))
}

func TestVerifyRejectsAlgNone(t *testing.T) {
	v := NewVerifier()
	if _, err := v.VerifySignedTransaction(jws("none", "com.ethanshen.msgguard.pro.monthly", 0), "com.ethanshen.msgguard.pro.monthly"); err == nil {
		t.Fatal("alg none must fail closed")
	}
}

func TestVerifyProductMismatch(t *testing.T) {
	v := NewVerifier()
	if _, err := v.VerifySignedTransaction(jws("ES256", "other.product", 0), "com.ethanshen.msgguard.pro.monthly"); err == nil {
		t.Fatal("product mismatch must fail")
	}
}

func TestVerifyExpired(t *testing.T) {
	v := NewVerifier()
	past := time.Now().Add(-time.Hour).UnixMilli()
	res, err := v.VerifySignedTransaction(jws("ES256", "com.ethanshen.msgguard.pro.monthly", past), "com.ethanshen.msgguard.pro.monthly")
	if err == nil {
		t.Fatal("expired must fail")
	}
	if res != nil && res.Valid {
		t.Fatal("expired result must not be valid")
	}
}

func TestVerifyOK(t *testing.T) {
	v := NewVerifier()
	future := time.Now().Add(time.Hour).UnixMilli()
	res, err := v.VerifySignedTransaction(jws("ES256", "com.ethanshen.msgguard.pro.monthly", future), "com.ethanshen.msgguard.pro.monthly")
	if err != nil {
		t.Fatal(err)
	}
	if !res.Valid || res.TransactionID != "tx-1" {
		t.Fatalf("got %+v", res)
	}
}
