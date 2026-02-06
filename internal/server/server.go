package server

import (
	"embed"
	"io/fs"
	"net/http"

	"github.com/datadog/sample-app-go/internal/handlers"
	"github.com/go-chi/chi/v5"
	chimiddleware "github.com/go-chi/chi/v5/middleware"
	chitrace "gopkg.in/DataDog/dd-trace-go.v1/contrib/go-chi/chi"
)

//go:embed static
var staticFS embed.FS

func New(h *handlers.Handlers, serviceName string) http.Handler {
	r := chi.NewRouter()
	r.Use(chimiddleware.RequestID)
	r.Use(chimiddleware.RealIP)
	r.Use(chimiddleware.Recoverer)
	r.Use(chitrace.Middleware(chitrace.WithServiceName(serviceName)))

	r.Route("/api", func(r chi.Router) {
		r.Route("/health", func(r chi.Router) {
			r.Get("/", h.Health)
			r.Get("/ready", h.Ready)
			r.Get("/live", h.Live)
		})
		r.Route("/users", func(r chi.Router) {
			r.Get("/", h.GetUsers)
			r.Post("/", h.CreateUser)
			r.Get("/{id}", h.GetUser)
			r.Put("/{id}", h.UpdateUser)
			r.Delete("/{id}", h.DeleteUser)
		})
		r.Route("/products", func(r chi.Router) {
			r.Get("/", h.GetProducts)
			r.Post("/", h.CreateProduct)
			r.Get("/search", h.SearchProducts)
			r.Get("/{id}", h.GetProduct)
		})
		r.Route("/orders", func(r chi.Router) {
			r.Get("/", h.GetOrders)
			r.Post("/", h.CreateOrder)
			r.Get("/{id}", h.GetOrder)
			r.Put("/{id}/status", h.UpdateOrderStatus)
		})
		r.Route("/metrics", func(r chi.Router) {
			r.Get("/demo", h.MetricsDemo)
			r.Post("/custom", h.MetricsCustom)
		})
	})

	// Static files: sub is the contents of static/ (index.html, css/, js/)
	sub, _ := fs.Sub(staticFS, "static")
	r.Handle("/css/*", http.FileServer(http.FS(sub)))
	r.Handle("/js/*", http.FileServer(http.FS(sub)))
	r.Get("/", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/" {
			http.NotFound(w, r)
			return
		}
		data, _ := fs.ReadFile(sub, "index.html")
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.Write(data)
	})

	return r
}
