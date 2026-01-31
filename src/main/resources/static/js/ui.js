(function () {
  const healthBadge = document.getElementById('healthBadge');
  const modalOverlay = document.getElementById('modalOverlay');
  const modalContent = document.getElementById('modalContent');

  function setHealth(up) {
    healthBadge.textContent = up ? 'API UP' : 'API DOWN';
    healthBadge.className = 'health-badge ' + (up ? 'up' : 'down');
  }

  async function checkHealth() {
    try {
      await api.health();
      setHealth(true);
    } catch (_) {
      setHealth(false);
    }
  }

  checkHealth();
  setInterval(checkHealth, 15000);

  function showModal(title, html) {
    modalContent.innerHTML = `<h3>${title}</h3>${html}`;
    modalOverlay.classList.add('visible');
  }

  function closeModal() {
    modalOverlay.classList.remove('visible');
  }

  modalOverlay.addEventListener('click', function (e) {
    if (e.target === modalOverlay) closeModal();
  });

  document.addEventListener('keydown', function (e) {
    if (e.key === 'Escape') closeModal();
  });

  // Tabs
  document.querySelectorAll('.tab').forEach(function (tab) {
    tab.addEventListener('click', function () {
      const name = this.getAttribute('data-tab');
      document.querySelectorAll('.tab').forEach(function (t) { t.classList.remove('active'); });
      document.querySelectorAll('.panel').forEach(function (p) { p.classList.remove('active'); });
      this.classList.add('active');
      document.getElementById('panel-' + name).classList.add('active');
      if (name === 'users') loadUsers();
      if (name === 'products') loadProducts();
      if (name === 'orders') loadOrders();
      if (name === 'health') loadHealth();
      if (name === 'metrics') loadMetrics();
    });
  });

  function escapeHtml(s) {
    const div = document.createElement('div');
    div.textContent = s;
    return div.innerHTML;
  }

  // Users
  function loadUsers() {
    const tbody = document.getElementById('usersTableBody');
    tbody.innerHTML = '<tr><td colspan="5" class="loading">Loading…</td></tr>';
    api.getUsers()
      .then(function (users) {
        if (!users.length) {
          tbody.innerHTML = '<tr><td colspan="5" class="empty">No users yet. Create one.</td></tr>';
          return;
        }
        tbody.innerHTML = users.map(function (u) {
          return '<tr>' +
            '<td>' + escapeHtml(String(u.id)) + '</td>' +
            '<td>' + escapeHtml(u.name || '') + '</td>' +
            '<td>' + escapeHtml(u.email || '') + '</td>' +
            '<td>' + escapeHtml(u.role || '') + '</td>' +
            '<td class="actions">' +
            '<button class="btn btn-secondary edit-user" data-id="' + u.id + '">Edit</button>' +
            '<button class="btn btn-danger delete-user" data-id="' + u.id + '">Delete</button>' +
            '</td></tr>';
        }).join('');
        tbody.querySelectorAll('.edit-user').forEach(function (btn) {
          btn.onclick = function () { showEditUser(Number(this.getAttribute('data-id'))); };
        });
        tbody.querySelectorAll('.delete-user').forEach(function (btn) {
          btn.onclick = function () { deleteUser(Number(this.getAttribute('data-id'))); };
        });
      })
      .catch(function (err) {
        tbody.innerHTML = '<tr><td colspan="5" class="error-msg">' + escapeHtml(err.message) + '</td></tr>';
      });
  }

  function showNewUser() {
    showModal('New User', `
      <form id="userForm">
        <div class="form-group"><label>Name</label><input name="name" required></div>
        <div class="form-group"><label>Email</label><input name="email" type="email" required></div>
        <div class="form-group"><label>Role</label><input name="role" value="user"></div>
        <div class="form-actions">
          <button type="button" class="btn btn-secondary" onclick="document.getElementById('modalOverlay').classList.remove('visible')">Cancel</button>
          <button type="submit" class="btn btn-primary">Create</button>
        </div>
      </form>
    `);
    document.getElementById('userForm').onsubmit = function (e) {
      e.preventDefault();
      const fd = new FormData(this);
      api.createUser({ name: fd.get('name'), email: fd.get('email'), role: fd.get('role') || 'user' })
        .then(function () { closeModal(); loadUsers(); })
        .catch(function (err) { modalContent.querySelector('.error-msg')?.remove(); modalContent.querySelector('form').insertAdjacentHTML('beforeend', '<p class="error-msg">' + escapeHtml(err.message) + '</p>'); });
    };
  }

  function showEditUser(id) {
    api.getUser(id).then(function (u) {
      showModal('Edit User', `
        <form id="userForm">
          <div class="form-group"><label>Name</label><input name="name" value="${escapeHtml(u.name || '')}" required></div>
          <div class="form-group"><label>Email</label><input name="email" type="email" value="${escapeHtml(u.email || '')}" required></div>
          <div class="form-group"><label>Role</label><input name="role" value="${escapeHtml(u.role || '')}"></div>
          <div class="form-actions">
            <button type="button" class="btn btn-secondary" onclick="document.getElementById('modalOverlay').classList.remove('visible')">Cancel</button>
            <button type="submit" class="btn btn-primary">Save</button>
          </div>
        </form>
      `);
      document.getElementById('userForm').onsubmit = function (e) {
        e.preventDefault();
        const fd = new FormData(this);
        api.updateUser(id, { name: fd.get('name'), email: fd.get('email'), role: fd.get('role') || 'user' })
          .then(function () { closeModal(); loadUsers(); })
          .catch(function (err) { modalContent.querySelector('.error-msg')?.remove(); modalContent.querySelector('form').insertAdjacentHTML('beforeend', '<p class="error-msg">' + escapeHtml(err.message) + '</p>'); });
      };
    }).catch(function (err) {
      showModal('Error', '<p class="error-msg">' + escapeHtml(err.message) + '</p>');
    });
  }

  function deleteUser(id) {
    if (!confirm('Delete this user?')) return;
    api.deleteUser(id).then(function () { loadUsers(); }).catch(function (err) { alert(err.message); });
  }

  document.getElementById('btn-new-user').onclick = showNewUser;

  // Products
  function loadProducts() {
    const tbody = document.getElementById('productsTableBody');
    tbody.innerHTML = '<tr><td colspan="5" class="loading">Loading…</td></tr>';
    api.getProducts()
      .then(function (products) {
        if (!products.length) {
          tbody.innerHTML = '<tr><td colspan="5" class="empty">No products.</td></tr>';
          return;
        }
        tbody.innerHTML = products.map(function (p) {
          return '<tr><td>' + escapeHtml(String(p.id)) + '</td><td>' + escapeHtml(p.name || '') + '</td><td>' + escapeHtml((p.description || '').slice(0, 40)) + (p.description && p.description.length > 40 ? '…' : '') + '</td><td>' + escapeHtml(String(p.price ?? '')) + '</td><td>' + escapeHtml(String(p.stock ?? '')) + '</td></tr>';
        }).join('');
      })
      .catch(function (err) {
        tbody.innerHTML = '<tr><td colspan="5" class="error-msg">' + escapeHtml(err.message) + '</td></tr>';
      });
  }

  document.getElementById('btn-search-products').onclick = function () {
    const q = document.getElementById('productSearch').value.trim();
    if (!q) { loadProducts(); return; }
    const tbody = document.getElementById('productsTableBody');
    tbody.innerHTML = '<tr><td colspan="5" class="loading">Searching…</td></tr>';
    api.searchProducts(q)
      .then(function (products) {
        if (!products.length) {
          tbody.innerHTML = '<tr><td colspan="5" class="empty">No matches.</td></tr>';
          return;
        }
        tbody.innerHTML = products.map(function (p) {
          return '<tr><td>' + escapeHtml(String(p.id)) + '</td><td>' + escapeHtml(p.name || '') + '</td><td>' + escapeHtml((p.description || '').slice(0, 40)) + '</td><td>' + escapeHtml(String(p.price ?? '')) + '</td><td>' + escapeHtml(String(p.stock ?? '')) + '</td></tr>';
        }).join('');
      })
      .catch(function (err) {
        tbody.innerHTML = '<tr><td colspan="5" class="error-msg">' + escapeHtml(err.message) + '</td></tr>';
      });
  };

  document.getElementById('btn-new-product').onclick = function () {
    showModal('New Product', `
      <form id="productForm">
        <div class="form-group"><label>Name</label><input name="name" required></div>
        <div class="form-group"><label>Description</label><input name="description"></div>
        <div class="form-group"><label>Price</label><input name="price" type="number" step="0.01" required></div>
        <div class="form-group"><label>Stock</label><input name="stock" type="number" value="0"></div>
        <div class="form-actions">
          <button type="button" class="btn btn-secondary" onclick="document.getElementById('modalOverlay').classList.remove('visible')">Cancel</button>
          <button type="submit" class="btn btn-primary">Create</button>
        </div>
      </form>
    `);
    document.getElementById('productForm').onsubmit = function (e) {
      e.preventDefault();
      const fd = new FormData(this);
      api.createProduct({
        name: fd.get('name'),
        description: fd.get('description') || '',
        price: parseFloat(fd.get('price')),
        stock: parseInt(fd.get('stock') || '0', 10)
      }).then(function () { closeModal(); loadProducts(); }).catch(function (err) {
        modalContent.querySelector('.error-msg')?.remove();
        modalContent.querySelector('form').insertAdjacentHTML('beforeend', '<p class="error-msg">' + escapeHtml(err.message) + '</p>');
      });
    };
  };

  // Orders
  function loadOrders() {
    const tbody = document.getElementById('ordersTableBody');
    tbody.innerHTML = '<tr><td colspan="5" class="loading">Loading…</td></tr>';
    api.getOrders()
      .then(function (orders) {
        if (!orders.length) {
          tbody.innerHTML = '<tr><td colspan="5" class="empty">No orders yet.</td></tr>';
          return;
        }
        tbody.innerHTML = orders.map(function (o) {
          const products = Array.isArray(o.productIds) ? o.productIds.join(', ') : (o.productIds || '');
          return '<tr><td>' + escapeHtml(String(o.id)) + '</td><td>' + escapeHtml(String(o.userId)) + '</td><td>' + escapeHtml(String(o.totalAmount ?? '')) + '</td><td>' + escapeHtml(o.status || '') + '</td><td>' + escapeHtml(products) + '</td></tr>';
        }).join('');
      })
      .catch(function (err) {
        tbody.innerHTML = '<tr><td colspan="5" class="error-msg">' + escapeHtml(err.message) + '</td></tr>';
      });
  }

  document.getElementById('btn-new-order').onclick = function () {
    Promise.all([api.getUsers(), api.getProducts()]).then(function ([users, products]) {
      const userOpts = users.map(function (u) { return '<option value="' + u.id + '">' + escapeHtml(u.name || 'User ' + u.id) + '</option>'; }).join('');
      const productOpts = products.map(function (p) { return '<option value="' + p.id + '">' + escapeHtml(p.name) + '</option>'; }).join('');
      showModal('New Order', `
        <form id="orderForm">
          <div class="form-group"><label>User</label><select name="userId">${userOpts}</select></div>
          <div class="form-group"><label>Products (IDs, comma-separated)</label><input name="productIds" placeholder="e.g. 1, 2"></div>
          <div class="form-group"><label>Total amount</label><input name="totalAmount" type="number" step="0.01" required></div>
          <div class="form-group"><label>Status</label><input name="status" value="pending"></div>
          <div class="form-actions">
            <button type="button" class="btn btn-secondary" onclick="document.getElementById('modalOverlay').classList.remove('visible')">Cancel</button>
            <button type="submit" class="btn btn-primary">Create</button>
          </div>
        </form>
      `);
      document.getElementById('orderForm').onsubmit = function (e) {
        e.preventDefault();
        const fd = new FormData(this);
        const productIds = (fd.get('productIds') || '').split(',').map(function (s) { return parseInt(s.trim(), 10); }).filter(Boolean);
        api.createOrder({
          userId: Number(fd.get('userId')),
          productIds: productIds,
          totalAmount: parseFloat(fd.get('totalAmount')),
          status: fd.get('status') || 'pending'
        }).then(function () { closeModal(); loadOrders(); }).catch(function (err) {
          modalContent.querySelector('.error-msg')?.remove();
          modalContent.querySelector('form').insertAdjacentHTML('beforeend', '<p class="error-msg">' + escapeHtml(err.message) + '</p>');
        });
      };
    }).catch(function (err) {
      showModal('Error', '<p class="error-msg">' + escapeHtml(err.message) + '</p>');
    });
  };

  // Health
  function loadHealth() {
    Promise.all([api.health(), api.ready(), api.live()]).then(function ([health, ready, live]) {
      document.getElementById('healthJson').textContent = JSON.stringify(health, null, 2);
      document.getElementById('readyJson').textContent = JSON.stringify(ready, null, 2);
      document.getElementById('liveJson').textContent = JSON.stringify(live, null, 2);
    }).catch(function (err) {
      document.getElementById('healthJson').textContent = 'Error: ' + err.message;
      document.getElementById('readyJson').textContent = '';
      document.getElementById('liveJson').textContent = '';
    });
  }

  // Metrics
  function loadMetrics() {
    document.getElementById('metricsJson').textContent = 'Loading…';
    api.getMetricsDemo().then(function (data) {
      document.getElementById('metricsJson').textContent = JSON.stringify(data, null, 2);
    }).catch(function (err) {
      document.getElementById('metricsJson').textContent = 'Error: ' + err.message;
    });
  }

  document.getElementById('btn-refresh-metrics').onclick = loadMetrics;

  // Initial load
  loadUsers();
})();
