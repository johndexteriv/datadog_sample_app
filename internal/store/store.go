package store

import (
	"sync"
	"sync/atomic"
	"time"

	"github.com/datadog/sample-app-go/internal/models"
)

type Store struct {
	users    map[int64]*models.User
	products map[int64]*models.Product
	orders   map[int64]*models.Order
	mu       sync.RWMutex
	userID   int64
	prodID   int64
	orderID  int64
}

func New() *Store {
	s := &Store{
		users:    make(map[int64]*models.User),
		products: make(map[int64]*models.Product),
		orders:   make(map[int64]*models.Order),
	}
	s.seed()
	return s
}

func (s *Store) seed() {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.createProductLocked(&models.Product{Name: "Laptop", Description: "High-performance laptop", Price: 999.99, Stock: 10})
	s.createProductLocked(&models.Product{Name: "Mouse", Description: "Wireless mouse", Price: 29.99, Stock: 50})
	s.createProductLocked(&models.Product{Name: "Keyboard", Description: "Mechanical keyboard", Price: 79.99, Stock: 30})
	s.createUserLocked(&models.User{Name: "John Doe", Email: "john@example.com", Role: "admin"})
	s.createUserLocked(&models.User{Name: "Jane Smith", Email: "jane@example.com", Role: "user"})
}

func (s *Store) createUserLocked(u *models.User) {
	id := atomic.AddInt64(&s.userID, 1)
	u.ID = id
	s.users[id] = u
}

func (s *Store) createProductLocked(p *models.Product) {
	id := atomic.AddInt64(&s.prodID, 1)
	p.ID = id
	s.products[id] = p
}

func (s *Store) GetAllUsers() []models.User {
	s.mu.RLock()
	defer s.mu.RUnlock()
	out := make([]models.User, 0, len(s.users))
	for _, u := range s.users {
		out = append(out, *u)
	}
	return out
}

func (s *Store) GetUserByID(id int64) *models.User {
	s.mu.RLock()
	defer s.mu.RUnlock()
	u, ok := s.users[id]
	if !ok {
		return nil
	}
	u2 := *u
	return &u2
}

func (s *Store) CreateUser(u *models.User) *models.User {
	s.mu.Lock()
	defer s.mu.Unlock()
	id := atomic.AddInt64(&s.userID, 1)
	u.ID = id
	s.users[id] = u
	u2 := *u
	return &u2
}

func (s *Store) UpdateUser(id int64, u *models.User) *models.User {
	s.mu.Lock()
	defer s.mu.Unlock()
	if _, ok := s.users[id]; !ok {
		return nil
	}
	u.ID = id
	s.users[id] = u
	u2 := *u
	return &u2
}

func (s *Store) DeleteUser(id int64) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	if _, ok := s.users[id]; !ok {
		return false
	}
	delete(s.users, id)
	return true
}

func (s *Store) GetAllProducts() []models.Product {
	s.mu.RLock()
	defer s.mu.RUnlock()
	out := make([]models.Product, 0, len(s.products))
	for _, p := range s.products {
		out = append(out, *p)
	}
	return out
}

func (s *Store) GetProductByID(id int64) *models.Product {
	s.mu.RLock()
	defer s.mu.RUnlock()
	p, ok := s.products[id]
	if !ok {
		return nil
	}
	p2 := *p
	return &p2
}

func (s *Store) CreateProduct(p *models.Product) *models.Product {
	s.mu.Lock()
	defer s.mu.Unlock()
	id := atomic.AddInt64(&s.prodID, 1)
	p.ID = id
	s.products[id] = p
	p2 := *p
	return &p2
}

func (s *Store) SearchProducts(query string) []models.Product {
	s.mu.RLock()
	defer s.mu.RUnlock()
	q := stringsToLower(query)
	out := make([]models.Product, 0)
	for _, p := range s.products {
		if contains(stringsToLower(p.Name), q) || contains(stringsToLower(p.Description), q) {
			out = append(out, *p)
		}
	}
	return out
}

func stringsToLower(s string) string {
	b := make([]byte, len(s))
	for i := 0; i < len(s); i++ {
		c := s[i]
		if c >= 'A' && c <= 'Z' {
			c += 'a' - 'A'
		}
		b[i] = c
	}
	return string(b)
}

func contains(hay, needle string) bool {
	if len(needle) == 0 {
		return true
	}
	return len(hay) >= len(needle) && indexOf(hay, needle) >= 0
}

func indexOf(s, sub string) int {
	for i := 0; i <= len(s)-len(sub); i++ {
		if s[i:i+len(sub)] == sub {
			return i
		}
	}
	return -1
}

func (s *Store) GetAllOrders() []models.Order {
	s.mu.RLock()
	defer s.mu.RUnlock()
	out := make([]models.Order, 0, len(s.orders))
	for _, o := range s.orders {
		out = append(out, *o)
	}
	return out
}

func (s *Store) GetOrderByID(id int64) *models.Order {
	s.mu.RLock()
	defer s.mu.RUnlock()
	o, ok := s.orders[id]
	if !ok {
		return nil
	}
	o2 := *o
	return &o2
}

func (s *Store) CreateOrder(o *models.Order) *models.Order {
	s.mu.Lock()
	defer s.mu.Unlock()
	id := atomic.AddInt64(&s.orderID, 1)
	o.ID = id
	if o.CreatedAt.IsZero() {
		o.CreatedAt = time.Now()
	}
	s.orders[id] = o
	o2 := *o
	return &o2
}

func (s *Store) UpdateOrderStatus(id int64, status string) *models.Order {
	s.mu.Lock()
	defer s.mu.Unlock()
	o, ok := s.orders[id]
	if !ok {
		return nil
	}
	o.Status = status
	o2 := *o
	return &o2
}
