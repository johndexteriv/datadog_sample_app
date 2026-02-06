package handlers

import (
	"encoding/json"
	"log/slog"
	"math/rand"
	"net/http"
	"strconv"
	"sync/atomic"
	"time"

	"github.com/DataDog/datadog-go/v5/statsd"
	"github.com/datadog/sample-app-go/internal/models"
	"github.com/datadog/sample-app-go/internal/store"
	"github.com/go-chi/chi/v5"
	"gopkg.in/DataDog/dd-trace-go.v1/ddtrace/tracer"
)

type Handlers struct {
	Store   *store.Store
	Statsd  *statsd.Client
	Counter int64
}

func New(store *store.Store, statsd *statsd.Client) *Handlers {
	return &Handlers{Store: store, Statsd: statsd}
}

func (h *Handlers) Health(w http.ResponseWriter, r *http.Request) {
	slog.Debug("Health check endpoint called")
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(map[string]any{
		"status":    "UP",
		"timestamp": time.Now().UTC().Format(time.RFC3339),
		"service":   "datadog-sample-app",
	})
}

func (h *Handlers) Ready(w http.ResponseWriter, r *http.Request) {
	slog.Debug("Readiness check endpoint called")
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(map[string]string{"status": "READY"})
}

func (h *Handlers) Live(w http.ResponseWriter, r *http.Request) {
	slog.Debug("Liveness check endpoint called")
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(map[string]string{"status": "ALIVE"})
}

func (h *Handlers) GetUsers(w http.ResponseWriter, r *http.Request) {
	slog.Info("Fetching all users")
	users := h.Store.GetAllUsers()
	writeJSON(w, users)
}

func (h *Handlers) GetUser(w http.ResponseWriter, r *http.Request) {
	id, _ := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	slog.Info("Fetching user", "id", id)
	u := h.Store.GetUserByID(id)
	if u == nil {
		w.WriteHeader(http.StatusNotFound)
		return
	}
	writeJSON(w, u)
}

func (h *Handlers) CreateUser(w http.ResponseWriter, r *http.Request) {
	var u models.User
	if err := json.NewDecoder(r.Body).Decode(&u); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	slog.Info("Creating new user", "name", u.Name)
	created := h.Store.CreateUser(&u)
	w.WriteHeader(http.StatusCreated)
	writeJSON(w, created)
}

func (h *Handlers) UpdateUser(w http.ResponseWriter, r *http.Request) {
	id, _ := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	var u models.User
	if err := json.NewDecoder(r.Body).Decode(&u); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	slog.Info("Updating user", "id", id)
	updated := h.Store.UpdateUser(id, &u)
	if updated == nil {
		w.WriteHeader(http.StatusNotFound)
		return
	}
	writeJSON(w, updated)
}

func (h *Handlers) DeleteUser(w http.ResponseWriter, r *http.Request) {
	id, _ := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	slog.Info("Deleting user", "id", id)
	if !h.Store.DeleteUser(id) {
		w.WriteHeader(http.StatusNotFound)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (h *Handlers) GetProducts(w http.ResponseWriter, r *http.Request) {
	slog.Info("Fetching all products")
	products := h.Store.GetAllProducts()
	writeJSON(w, products)
}

func (h *Handlers) GetProduct(w http.ResponseWriter, r *http.Request) {
	id, _ := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	slog.Info("Fetching product", "id", id)
	p := h.Store.GetProductByID(id)
	if p == nil {
		w.WriteHeader(http.StatusNotFound)
		return
	}
	writeJSON(w, p)
}

func (h *Handlers) CreateProduct(w http.ResponseWriter, r *http.Request) {
	var p models.Product
	if err := json.NewDecoder(r.Body).Decode(&p); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	slog.Info("Creating new product", "name", p.Name)
	created := h.Store.CreateProduct(&p)
	w.WriteHeader(http.StatusCreated)
	writeJSON(w, created)
}

func (h *Handlers) SearchProducts(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query().Get("query")
	slog.Info("Searching products", "query", query)
	products := h.Store.SearchProducts(query)
	writeJSON(w, products)
}

func (h *Handlers) GetOrders(w http.ResponseWriter, r *http.Request) {
	slog.Info("Fetching all orders")
	orders := h.Store.GetAllOrders()
	writeJSON(w, orders)
}

func (h *Handlers) GetOrder(w http.ResponseWriter, r *http.Request) {
	id, _ := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	slog.Info("Fetching order", "id", id)
	o := h.Store.GetOrderByID(id)
	if o == nil {
		w.WriteHeader(http.StatusNotFound)
		return
	}
	writeJSON(w, o)
}

func (h *Handlers) CreateOrder(w http.ResponseWriter, r *http.Request) {
	var o models.Order
	if err := json.NewDecoder(r.Body).Decode(&o); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	slog.Info("Creating new order", "userId", o.UserID)
	created := h.Store.CreateOrder(&o)
	w.WriteHeader(http.StatusCreated)
	writeJSON(w, created)
}

func (h *Handlers) UpdateOrderStatus(w http.ResponseWriter, r *http.Request) {
	id, _ := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	status := r.URL.Query().Get("status")
	slog.Info("Updating order status", "id", id, "status", status)
	updated := h.Store.UpdateOrderStatus(id, status)
	if updated == nil {
		w.WriteHeader(http.StatusNotFound)
		return
	}
	writeJSON(w, updated)
}

func (h *Handlers) MetricsDemo(w http.ResponseWriter, r *http.Request) {
	span, _ := tracer.SpanFromContext(r.Context())
	if span != nil {
		span.SetOperationName("metrics.demo")
	}
	slog.Info("Demo metrics endpoint called")
	atomic.AddInt64(&h.Counter, 1)
	if h.Statsd != nil {
		_ = h.Statsd.Incr("sample_app.requests", []string{"endpoint:metrics"}, 1)
	}
	writeJSON(w, map[string]any{
		"message":    "Metrics demo endpoint",
		"counter":    atomic.LoadInt64(&h.Counter),
		"randomValue": rand.Intn(100),
	})
}

func (h *Handlers) MetricsCustom(w http.ResponseWriter, r *http.Request) {
	span, _ := tracer.SpanFromContext(r.Context())
	if span != nil {
		span.SetOperationName("metrics.custom")
	}
	name := r.URL.Query().Get("name")
	valStr := r.URL.Query().Get("value")
	if valStr == "" {
		valStr = "1"
	}
	value, _ := strconv.ParseFloat(valStr, 64)
	slog.Info("Custom metric", "name", name, "value", value)
	atomic.AddInt64(&h.Counter, 1)
	if h.Statsd != nil {
		_ = h.Statsd.Incr("sample_app.requests", []string{"endpoint:metrics"}, 1)
		_ = h.Statsd.Gauge(name, value, []string{}, 1)
	}
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(map[string]string{
		"status": "Metric recorded",
		"name":   name,
		"value":  strconv.FormatFloat(value, 'f', -1, 64),
	})
}

func writeJSON(w http.ResponseWriter, v any) {
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(v)
}
