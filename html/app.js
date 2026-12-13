const RESOURCE = GetParentResourceName();

async function nuiPost(endpoint, payload = {}) {
    const res = await fetch(`https://${RESOURCE}/${endpoint}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(payload)
    });
    return res.json();
}

function showToast(message, type = 'info') {
    const container = document.getElementById('toast-container');
    const el = document.createElement('div');
    el.className = `toast ${type}`;
    el.textContent = message;
    container.appendChild(el);
    setTimeout(() => el.remove(), 3500);
}

let currencyCfg = { Symbol: '$', Format: 'prefix' };
function formatMoney(amount) {
    const num = Math.floor(Number(amount) || 0).toLocaleString('en-US');
    return currencyCfg.Format === 'suffix' ? `${num}${currencyCfg.Symbol}` : `${currencyCfg.Symbol}${num}`;
}

function escapeHtml(str) {
    return String(str ?? '')
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;');
}

function hideAllMainViews() {
    document.getElementById('showroom-app').classList.add('hidden');
    document.getElementById('mdt-app').classList.add('hidden');
    document.getElementById('invoice-app').classList.add('hidden');
    document.getElementById('delivery-confirm-app').classList.add('hidden');
}

// =========================================================================
// 1. SHOWROOM LOGIC
// =========================================================================
const ShowroomState = {
    vehicles: [],
    categories: [],
    colors: [],
    selectedCategory: 'All',
    search: '',
    selectedVehicle: null,
    selectedColor: null,
    autoRotate: true,
    isDragging: false,
    lastX: 0
};

function renderShowroomCategories() {
    const wrap = document.getElementById('sr-categories');
    const cats = ['All', ...ShowroomState.categories];
    wrap.innerHTML = cats.map(c =>
        `<button class="cat-pill ${ShowroomState.selectedCategory === c ? 'active' : ''}" data-cat="${escapeHtml(c)}">${escapeHtml(c)}</button>`
    ).join('');

    wrap.querySelectorAll('.cat-pill').forEach(btn => {
        btn.addEventListener('click', () => {
            ShowroomState.selectedCategory = btn.dataset.cat;
            renderShowroomCategories();
            renderShowroomVehicles();
        });
    });
}

function getStatusClass(status) {
    if (status === 'Available') return 'available';
    if (status === 'Reserved') return 'reserved';
    return 'out';
}

function renderShowroomVehicles() {
    const list = document.getElementById('sr-vehicle-list');
    const term = ShowroomState.search.toLowerCase();
    const filtered = ShowroomState.vehicles.filter(v => {
        const catOk = ShowroomState.selectedCategory === 'All' || v.category === ShowroomState.selectedCategory;
        const searchOk = !term || v.label.toLowerCase().includes(term) || v.spawncode.toLowerCase().includes(term);
        return catOk && searchOk;
    });

    if (filtered.length === 0) {
        list.innerHTML = '<div class="empty-state">No matching vehicles</div>';
        return;
    }

    list.innerHTML = filtered.map(v => {
        const active = ShowroomState.selectedVehicle && ShowroomState.selectedVehicle.spawncode === v.spawncode;
        return `
            <div class="sr-veh-item ${active ? 'active' : ''}" data-code="${escapeHtml(v.spawncode)}">
                <div class="sr-veh-item-top">
                    <span class="sr-veh-item-name">${escapeHtml(v.label)}</span>
                    <span class="sr-veh-item-price">${formatMoney(v.price)}</span>
                </div>
                <div class="sr-veh-item-bottom">
                    <span>${escapeHtml(v.category)}</span>
                    <span class="status-badge ${getStatusClass(v.status)}">${escapeHtml(v.status)}</span>
                </div>
            </div>
        `;
    }).join('');

    list.querySelectorAll('.sr-veh-item').forEach(el => {
        el.addEventListener('click', async () => {
            const code = el.dataset.code;
            const veh = ShowroomState.vehicles.find(x => x.spawncode === code);
            if (!veh) return;
            ShowroomState.selectedVehicle = veh;
            renderShowroomVehicles();
            updateShowroomPanel(veh);
            const res = await nuiPost('showroom:selectVehicle', { spawncode: code });
            if (res && res.specs) applyShowroomSpecs(res.specs);
        });
    });
}

function updateShowroomPanel(veh) {
    if (!veh) return;
    document.getElementById('sr-veh-category').textContent = veh.category;
    document.getElementById('sr-veh-name').textContent = veh.label;
    document.getElementById('sr-veh-price').textContent = formatMoney(veh.price);
    document.getElementById('spec-stock').textContent = `${veh.available} / ${veh.stock}`;

    const badge = document.getElementById('sr-availability-badge');
    badge.textContent = veh.status;
    badge.className = `status-badge ${getStatusClass(veh.status)}`;
}

function applyShowroomSpecs(specs) {
    if (!specs) return;
    document.getElementById('spec-speed-val').textContent = `${specs.topSpeedKmh} km/h (${specs.topSpeedMph} mph)`;
    document.getElementById('spec-speed-bar').style.width = `${specs.speedRating}%`;

    document.getElementById('spec-accel-val').textContent = `${specs.accelRating}%`;
    document.getElementById('spec-accel-bar').style.width = `${specs.accelRating}%`;

    document.getElementById('spec-brake-val').textContent = `${specs.brakingRating}%`;
    document.getElementById('spec-brake-bar').style.width = `${specs.brakingRating}%`;

    document.getElementById('spec-traction-val').textContent = `${specs.tractionRating}%`;
    document.getElementById('spec-traction-bar').style.width = `${specs.tractionRating}%`;

    document.getElementById('spec-power').textContent = `${specs.powerHp} HP`;
    document.getElementById('spec-torque').textContent = `${specs.torqueNm} Nm`;
    document.getElementById('spec-seats').textContent = specs.seats;
}

function renderShowroomColors() {
    const wrap = document.getElementById('sr-color-swatches');
    wrap.innerHTML = ShowroomState.colors.map((c, idx) =>
        `<div class="swatch ${(ShowroomState.selectedColor ? ShowroomState.selectedColor.id === c.id : idx === 0) ? 'active' : ''}"
              style="background:${escapeHtml(c.hex)}" title="${escapeHtml(c.label)}" data-id="${escapeHtml(c.id)}"></div>`
    ).join('');

    wrap.querySelectorAll('.swatch').forEach(el => {
        el.addEventListener('click', () => {
            ShowroomState.selectedColor = ShowroomState.colors.find(c => c.id === el.dataset.id);
            renderShowroomColors();
            nuiPost('showroom:selectColor', { colorId: el.dataset.id });
        });
    });
}

document.getElementById('sr-search').addEventListener('input', (e) => {
    ShowroomState.search = e.target.value;
    renderShowroomVehicles();
});

document.getElementById('sr-close-btn').addEventListener('click', () => {
    nuiPost('showroom:close');
});

document.getElementById('sr-autorotate-btn').addEventListener('click', (e) => {
    ShowroomState.autoRotate = !ShowroomState.autoRotate;
    e.currentTarget.classList.toggle('active', ShowroomState.autoRotate);
    nuiPost('showroom:toggleAutoRotate', { enabled: ShowroomState.autoRotate });
});

document.getElementById('sr-testdrive-btn').addEventListener('click', () => {
    if (!ShowroomState.selectedVehicle) return;
    nuiPost('showroom:testDrive', { spawncode: ShowroomState.selectedVehicle.spawncode });
});

const dragArea = document.getElementById('sr-drag-area');
dragArea.addEventListener('mousedown', (e) => {
    ShowroomState.isDragging = true;
    ShowroomState.lastX = e.clientX;
    ShowroomState.autoRotate = false;
    document.getElementById('sr-autorotate-btn').classList.remove('active');
});
window.addEventListener('mouseup', () => { ShowroomState.isDragging = false; });
window.addEventListener('mousemove', (e) => {
    if (!ShowroomState.isDragging) return;
    const delta = e.clientX - ShowroomState.lastX;
    ShowroomState.lastX = e.clientX;
    if (Math.abs(delta) > 0) {
        nuiPost('showroom:rotate', { delta });
    }
});

// =========================================================================
// 2. DEALER MDT LOGIC
// =========================================================================
const MdtState = {
    dealership: null,
    permissions: {},
    home: null,
    colors: [],
    stock: [],
    cart: {}, // [spawncode] = { spawncode, label, qty }
    nearbyPlayers: [],
    saleColorId: 'black',
    financeMode: 'deposit'
};

function setupMdtPermissions() {
    const p = MdtState.permissions || {};
    document.getElementById('nav-givecar').classList.toggle('hidden', !p.sellVehicle);
    document.getElementById('nav-finance').classList.toggle('hidden', !p.viewFinance);
    document.getElementById('finance-owner-actions').classList.toggle('hidden', !p.manageFinance);

    const showBossDivider = p.manageEmployees || p.viewAnalytics;
    document.getElementById('mdt-boss-section').classList.toggle('hidden', !showBossDivider);
    document.getElementById('nav-employees').classList.toggle('hidden', !p.manageEmployees);
    document.getElementById('nav-analytics').classList.toggle('hidden', !p.viewAnalytics);
}

function renderMdtHome(home) {
    if (!home) return;
    MdtState.home = home;
    document.getElementById('mdt-dealer-name').textContent = home.employee.dealershipLabel;
    document.getElementById('mdt-emp-rank').textContent = home.employee.rank;
    document.getElementById('home-emp-name').textContent = home.employee.name;
    document.getElementById('home-dealer-subtitle').textContent = `${home.employee.dealershipLabel} • ${home.employee.rank}`;

    document.getElementById('home-stat-sales').textContent = home.stats.total_sales || 0;
    document.getElementById('home-stat-revenue').textContent = formatMoney(home.stats.total_revenue || 0);
    document.getElementById('home-stat-stock').textContent = home.stats.total_stock_delivered || 0;
    document.getElementById('home-stat-deliveries').textContent = home.stats.total_deliveries || 0;

    // Profile tab
    document.getElementById('prof-name').textContent = home.employee.name;
    document.getElementById('prof-id').textContent = home.employee.identifier;
    document.getElementById('prof-dealer').textContent = home.employee.dealershipLabel;
    document.getElementById('prof-rank').textContent = home.employee.rank;
    document.getElementById('prof-sales').textContent = home.stats.total_sales || 0;
    document.getElementById('prof-rev').textContent = formatMoney(home.stats.total_revenue || 0);
    document.getElementById('prof-comm').textContent = formatMoney(home.stats.total_commission || 0);
    document.getElementById('prof-del').textContent = home.stats.total_deliveries || 0;

    const salesBody = document.getElementById('home-recent-sales');
    salesBody.innerHTML = (home.recentSales && home.recentSales.length)
        ? home.recentSales.map(s => `
            <tr>
                <td>${escapeHtml(s.vehicle_label)}</td>
                <td>${escapeHtml(s.customer_name)}</td>
                <td>${escapeHtml(s.plate)}</td>
                <td>${formatMoney(s.price)}</td>
                <td>${escapeHtml(s.created_at)}</td>
            </tr>`).join('')
        : '<tr><td colspan="5" class="empty-state">No personal sales recorded yet</td></tr>';

    const actWrap = document.getElementById('home-recent-activities');
    actWrap.innerHTML = (home.recentActivities && home.recentActivities.length)
        ? home.recentActivities.map(a => `
            <div class="activity-item">
                <span>${escapeHtml(a.details)}</span>
                <span class="activity-time">${escapeHtml(a.created_at)}</span>
            </div>`).join('')
        : '<div class="empty-state">No recent activity</div>';
}

function getCartTotal() {
    return Object.values(MdtState.cart).reduce((sum, item) => sum + item.qty, 0);
}

function renderStockCart() {
    const max = (MdtState.dealership && MdtState.dealership.maxVehiclesPerOrder) || 4;
    const total = getCartTotal();
    document.getElementById('cart-count-badge').textContent = `${total} / ${max}`;
    document.getElementById('cart-total-units').textContent = total;
    document.getElementById('confirm-delivery-btn').disabled = total === 0 || !MdtState.permissions.requestStock;

    const list = document.getElementById('stock-cart-list');
    const items = Object.values(MdtState.cart);
    if (items.length === 0) {
        list.innerHTML = '<div class="empty-state">No vehicles selected</div>';
        return;
    }

    list.innerHTML = items.map(item => `
        <div class="cart-item">
            <div>
                <div style="font-weight:600">${escapeHtml(item.label)}</div>
                <div style="font-size:11px;color:var(--text-muted)">${escapeHtml(item.spawncode)}</div>
            </div>
            <div class="cart-qty-controls">
                <button class="qty-btn" data-act="dec" data-code="${escapeHtml(item.spawncode)}">-</button>
                <strong>${item.qty}</strong>
                <button class="qty-btn" data-act="inc" data-code="${escapeHtml(item.spawncode)}">+</button>
            </div>
        </div>
    `).join('');

    list.querySelectorAll('.qty-btn').forEach(btn => {
        btn.addEventListener('click', () => {
            const code = btn.dataset.code;
            const act = btn.dataset.act;
            if (act === 'dec') {
                MdtState.cart[code].qty -= 1;
                if (MdtState.cart[code].qty <= 0) delete MdtState.cart[code];
            } else {
                if (getCartTotal() >= max) {
                    showToast(`Maximum ${max} vehicles per delivery order`, 'error');
                    return;
                }
                MdtState.cart[code].qty += 1;
            }
            renderStockCart();
        });
    });
}

function renderStockGrid() {
    const grid = document.getElementById('stock-grid');
    const term = document.getElementById('stock-search').value.toLowerCase();
    const filtered = MdtState.stock.filter(v =>
        !term || v.label.toLowerCase().includes(term) || v.spawncode.toLowerCase().includes(term) || v.category.toLowerCase().includes(term)
    );

    grid.innerHTML = filtered.map(v => `
        <div class="stock-card">
            <div class="stock-card-top">
                <div>
                    <div class="stock-card-name">${escapeHtml(v.label)}</div>
                    <div class="stock-card-code">${escapeHtml(v.spawncode)} • ${escapeHtml(v.category)}</div>
                </div>
                <span class="status-badge ${getStatusClass(v.status)}">${v.available}</span>
            </div>
            <div class="stock-card-meta">
                <span>Price</span>
                <strong>${formatMoney(v.price)}</strong>
            </div>
            <div class="stock-card-footer">
                <span style="font-size:11px;color:var(--text-muted)">In Stock: ${v.stock}</span>
                <button class="btn-add-stock" data-code="${escapeHtml(v.spawncode)}" title="Add to delivery">+</button>
            </div>
        </div>
    `).join('');

    grid.querySelectorAll('.btn-add-stock').forEach(btn => {
        btn.addEventListener('click', () => {
            if (!MdtState.permissions.requestStock) {
                showToast('You do not have permission to request stock', 'error');
                return;
            }
            const max = (MdtState.dealership && MdtState.dealership.maxVehiclesPerOrder) || 4;
            if (getCartTotal() >= max) {
                showToast(`Maximum ${max} vehicles per delivery order`, 'error');
                return;
            }
            const code = btn.dataset.code;
            const veh = MdtState.stock.find(x => x.spawncode === code);
            if (!veh) return;
            if (!MdtState.cart[code]) {
                MdtState.cart[code] = { spawncode: veh.spawncode, label: veh.label, qty: 0 };
            }
            MdtState.cart[code].qty += 1;
            renderStockCart();
        });
    });
}

document.getElementById('stock-search').addEventListener('input', renderStockGrid);

document.getElementById('confirm-delivery-btn').addEventListener('click', async () => {
    const items = Object.values(MdtState.cart).map(i => ({ spawncode: i.spawncode, quantity: i.qty }));
    if (items.length === 0) return;

    const res = await nuiPost('mdt:createDeliveryOrder', { items });
    if (!res || !res.ok) {
        showToast((res && res.error) || 'Failed to create delivery order', 'error');
    } else {
        MdtState.cart = {};
        renderStockCart();
    }
});

// Give Car Tab
async function loadGiveCarTab() {
    const [stockRes, nearRes] = await Promise.all([
        nuiPost('mdt:getStock'),
        nuiPost('mdt:getNearbyPlayers')
    ]);

    if (stockRes && stockRes.ok) MdtState.stock = stockRes.vehicles || [];
    MdtState.nearbyPlayers = (nearRes && nearRes.ok) ? (nearRes.players || []) : [];

    const custSel = document.getElementById('sale-customer-select');
    custSel.innerHTML = MdtState.nearbyPlayers.length
        ? MdtState.nearbyPlayers.map(p => `<option value="${p.serverId}">${escapeHtml(p.name)} (ID: ${p.serverId} • ${p.distance}m)</option>`).join('')
        : '<option value="">No nearby customers found</option>';

    const availVehicles = MdtState.stock.filter(v => v.available > 0);
    const vehSel = document.getElementById('sale-vehicle-select');
    vehSel.innerHTML = availVehicles.length
        ? availVehicles.map(v => `<option value="${escapeHtml(v.spawncode)}">${escapeHtml(v.label)} (${v.available} in stock) - ${formatMoney(v.price)}</option>`).join('')
        : '<option value="">No vehicles currently in stock</option>';

    renderSaleColors();
    updateSaleSummary();
}

function renderSaleColors() {
    const wrap = document.getElementById('sale-color-swatches');
    wrap.innerHTML = MdtState.colors.map(c =>
        `<div class="swatch ${MdtState.saleColorId === c.id ? 'active' : ''}" style="background:${escapeHtml(c.hex)}" title="${escapeHtml(c.label)}" data-id="${escapeHtml(c.id)}"></div>`
    ).join('');

    wrap.querySelectorAll('.swatch').forEach(el => {
        el.addEventListener('click', () => {
            MdtState.saleColorId = el.dataset.id;
            renderSaleColors();
            updateSaleSummary();
        });
    });
}

function updateSaleSummary() {
    const code = document.getElementById('sale-vehicle-select').value;
    const veh = MdtState.stock.find(v => v.spawncode === code);
    const col = MdtState.colors.find(c => c.id === MdtState.saleColorId) || { label: 'Black' };

    document.getElementById('sum-veh-name').textContent = veh ? veh.label : '-';
    document.getElementById('sum-veh-cat').textContent = veh ? veh.category : '-';
    document.getElementById('sum-veh-stock').textContent = veh ? veh.available : 0;
    document.getElementById('sum-veh-color').textContent = col.label;
    document.getElementById('sum-veh-price').textContent = veh ? formatMoney(veh.price) : formatMoney(0);
}

document.getElementById('sale-vehicle-select').addEventListener('change', updateSaleSummary);
document.getElementById('refresh-nearby-btn').addEventListener('click', loadGiveCarTab);

document.getElementById('send-invoice-btn').addEventListener('click', async () => {
    const targetSrc = Number(document.getElementById('sale-customer-select').value);
    const spawncode = document.getElementById('sale-vehicle-select').value;
    if (!targetSrc) { showToast('Select a nearby customer', 'error'); return; }
    if (!spawncode) { showToast('Select an in-stock vehicle', 'error'); return; }

    const res = await nuiPost('mdt:sendSaleInvoice', {
        targetSrc,
        spawncode,
        colorId: MdtState.saleColorId
    });
    if (res && res.ok) {
        showToast(res.message || 'Invoice sent to customer', 'success');
    } else {
        showToast((res && res.message) || 'Failed to send invoice', 'error');
    }
});

// Finance Tab
async function loadFinanceTab() {
    const res = await nuiPost('mdt:getFinance');
    if (!res || !res.ok || !res.data) return;

    const acc = res.data.account;
    document.getElementById('fin-balance').textContent = formatMoney(acc.balance);
    document.getElementById('fin-revenue').textContent = formatMoney(acc.total_revenue);
    document.getElementById('fin-deposits').textContent = formatMoney(acc.total_deposits);
    document.getElementById('fin-withdrawals').textContent = formatMoney(acc.total_withdrawals);
    document.getElementById('fin-stock-spent').textContent = formatMoney(acc.total_stock_spent);
    document.getElementById('fin-commissions').textContent = formatMoney(acc.total_commissions);

    const tbody = document.getElementById('fin-tx-body');
    const txs = res.data.transactions || [];
    tbody.innerHTML = txs.length
        ? txs.map(t => `
            <tr>
                <td>${escapeHtml(t.transaction_uid)}</td>
                <td>${escapeHtml(t.tx_type)}</td>
                <td>${escapeHtml(t.employee_name)}</td>
                <td>${formatMoney(t.amount)}</td>
                <td>${formatMoney(t.previous_balance)}</td>
                <td>${formatMoney(t.new_balance)}</td>
                <td>${escapeHtml(t.reason)}</td>
                <td>${escapeHtml(t.created_at)}</td>
            </tr>`).join('')
        : '<tr><td colspan="8" class="empty-state">No financial transactions yet</td></tr>';
}

function openFinanceModal(mode) {
    MdtState.financeMode = mode;
    document.getElementById('fin-modal-title').textContent = mode === 'deposit' ? 'Deposit Funds' : 'Withdraw Funds';
    document.getElementById('fin-reason-group').classList.toggle('hidden', mode === 'deposit');
    document.getElementById('fin-modal-amount').value = '';
    document.getElementById('fin-modal-reason').value = '';
    document.getElementById('finance-modal').classList.remove('hidden');
}

document.getElementById('open-deposit-btn').addEventListener('click', () => openFinanceModal('deposit'));
document.getElementById('open-withdraw-btn').addEventListener('click', () => openFinanceModal('withdraw'));
document.getElementById('fin-modal-close').addEventListener('click', () => document.getElementById('finance-modal').classList.add('hidden'));
document.getElementById('fin-modal-cancel').addEventListener('click', () => document.getElementById('finance-modal').classList.add('hidden'));

document.getElementById('fin-modal-submit').addEventListener('click', async () => {
    const amount = Number(document.getElementById('fin-modal-amount').value);
    const accountType = document.getElementById('fin-modal-account').value;
    const reason = document.getElementById('fin-modal-reason').value;

    const endpoint = MdtState.financeMode === 'deposit' ? 'mdt:depositFinance' : 'mdt:withdrawFinance';
    const res = await nuiPost(endpoint, { amount, accountType, reason });
    if (res && res.ok) {
        showToast(res.message, 'success');
        document.getElementById('finance-modal').classList.add('hidden');
        loadFinanceTab();
    } else {
        showToast((res && res.message) || 'Operation failed', 'error');
    }
});

// Sales History & Deliveries
async function loadSalesHistoryTab() {
    const res = await nuiPost('mdt:getSalesHistory');
    const tbody = document.getElementById('sales-history-body');
    const sales = (res && res.ok) ? (res.sales || []) : [];
    tbody.innerHTML = sales.length
        ? sales.map(s => `
            <tr>
                <td>${escapeHtml(s.sale_uid)}</td>
                <td>${escapeHtml(s.vehicle_label)}</td>
                <td>${escapeHtml(s.color_name)}</td>
                <td>${escapeHtml(s.plate)}</td>
                <td>${escapeHtml(s.customer_name)}</td>
                <td>${escapeHtml(s.employee_name)}</td>
                <td>${escapeHtml(s.payment_method).toUpperCase()}</td>
                <td>${formatMoney(s.price)}</td>
                <td>${escapeHtml(s.created_at)}</td>
            </tr>`).join('')
        : '<tr><td colspan="9" class="empty-state">No sales recorded</td></tr>';
}

async function loadDeliveriesTab() {
    const res = await nuiPost('mdt:getDeliveries');
    const tbody = document.getElementById('deliveries-body');
    const list = (res && res.ok) ? (res.deliveries || []) : [];
    tbody.innerHTML = list.length
        ? list.map(d => {
            const summary = (d.vehicles || []).map(v => `${v.label} x${v.quantity}`).join(', ');
            return `
            <tr>
                <td>${escapeHtml(d.delivery_uid)}</td>
                <td>${escapeHtml(d.employee_name)}</td>
                <td>${escapeHtml(summary || '-')}</td>
                <td>${d.total_vehicles}</td>
                <td>${escapeHtml(d.status)}</td>
                <td>${escapeHtml(d.created_at)}</td>
                <td>${escapeHtml(d.completed_at || '-')}</td>
            </tr>`;
        }).join('')
        : '<tr><td colspan="7" class="empty-state">No stock deliveries found</td></tr>';
}

// Boss Tabs
async function loadEmployeesTab() {
    const search = document.getElementById('emp-search').value;
    const res = await nuiPost('mdt:getEmployees', { search });
    const tbody = document.getElementById('employees-body');
    const emps = (res && res.ok) ? (res.employees || []) : [];
    tbody.innerHTML = emps.length
        ? emps.map(e => `
            <tr>
                <td>${escapeHtml(e.employee_name)}</td>
                <td>${escapeHtml(e.employee_identifier)}</td>
                <td>${e.job_grade}</td>
                <td>${e.total_sales}</td>
                <td>${formatMoney(e.total_revenue)}</td>
                <td>${e.total_deliveries}</td>
                <td>${e.total_stock_delivered}</td>
                <td>${escapeHtml(e.last_activity)}</td>
            </tr>`).join('')
        : '<tr><td colspan="8" class="empty-state">No employees found</td></tr>';
}
document.getElementById('emp-search').addEventListener('input', loadEmployeesTab);

function drawAnalyticsChart(dailyData) {
    const canvas = document.getElementById('analytics-chart');
    const ctx = canvas.getContext('2d');
    const w = canvas.width;
    const h = canvas.height;
    ctx.clearRect(0, 0, w, h);

    if (!dailyData || dailyData.length === 0) {
        ctx.fillStyle = '#6b7280';
        ctx.font = '13px Inter, sans-serif';
        ctx.textAlign = 'center';
        ctx.fillText('No sales data in the last 7 days', w / 2, h / 2);
        return;
    }

    const maxRev = Math.max(...dailyData.map(d => Number(d.revenue) || 0), 1);
    const padX = 50;
    const padY = 30;
    const chartW = w - padX * 2;
    const chartH = h - padY * 2;
    const barW = Math.min(48, (chartW / dailyData.length) * 0.55);
    const step = chartW / dailyData.length;

    ctx.strokeStyle = '#282e40';
    ctx.lineWidth = 1;
    ctx.beginPath();
    ctx.moveTo(padX, h - padY);
    ctx.lineTo(w - padX, h - padY);
    ctx.stroke();

    dailyData.forEach((d, idx) => {
        const val = Number(d.revenue) || 0;
        const barH = Math.max(4, (val / maxRev) * chartH);
        const x = padX + idx * step + (step - barW) / 2;
        const y = h - padY - barH;

        ctx.fillStyle = '#FF4500';
        ctx.fillRect(x, y, barW, barH);

        ctx.fillStyle = '#9ca3af';
        ctx.font = '11px Inter, sans-serif';
        ctx.textAlign = 'center';
        ctx.fillText(d.day_label, x + barW / 2, h - 10);
        ctx.fillStyle = '#f3f4f6';
        ctx.fillText(formatMoney(val), x + barW / 2, y - 6);
    });
}

async function loadAnalyticsTab() {
    const res = await nuiPost('mdt:getAnalytics');
    if (!res || !res.ok || !res.data) return;

    const p = res.data.periods || {};
    document.getElementById('ana-daily-rev').textContent = formatMoney(p.daily_revenue || 0);
    document.getElementById('ana-weekly-rev').textContent = formatMoney(p.weekly_revenue || 0);
    document.getElementById('ana-monthly-rev').textContent = formatMoney(p.monthly_revenue || 0);
    document.getElementById('ana-del-comp').textContent = (res.data.deliveries && res.data.deliveries.completed_orders) || 0;

    drawAnalyticsChart(res.data.dailyChart || []);

    const topBody = document.getElementById('ana-top-vehicles');
    const topV = res.data.topVehicles || [];
    topBody.innerHTML = topV.length
        ? topV.map(v => `<tr><td>${escapeHtml(v.vehicle_label)}</td><td>${v.units_sold}</td><td>${formatMoney(v.revenue)}</td></tr>`).join('')
        : '<tr><td colspan="3" class="empty-state">No sales yet</td></tr>';

    const lbBody = document.getElementById('ana-leaderboard');
    const lb = res.data.leaderboard || [];
    lbBody.innerHTML = lb.length
        ? lb.map(e => `<tr><td>${escapeHtml(e.employee_name)}</td><td>${e.total_sales}</td><td>${formatMoney(e.total_revenue)}</td><td>${e.total_deliveries}</td></tr>`).join('')
        : '<tr><td colspan="4" class="empty-state">No staff data</td></tr>';
}

// MDT Navigation
document.querySelectorAll('.mdt-nav-item').forEach(btn => {
    btn.addEventListener('click', async () => {
        const tab = btn.dataset.tab;
        document.querySelectorAll('.mdt-nav-item').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        document.querySelectorAll('.mdt-tab').forEach(t => t.classList.remove('active'));
        document.getElementById(`tab-${tab}`).classList.add('active');

        if (tab === 'home') {
            const res = await nuiPost('mdt:getHome');
            if (res && res.ok) renderMdtHome(res.data);
        } else if (tab === 'stock') {
            const res = await nuiPost('mdt:getStock');
            if (res && res.ok) {
                MdtState.stock = res.vehicles || [];
                renderStockGrid();
                renderStockCart();
            }
        } else if (tab === 'givecar') {
            loadGiveCarTab();
        } else if (tab === 'finance') {
            loadFinanceTab();
        } else if (tab === 'sales') {
            loadSalesHistoryTab();
        } else if (tab === 'deliveries') {
            loadDeliveriesTab();
        } else if (tab === 'employees') {
            loadEmployeesTab();
        } else if (tab === 'analytics') {
            loadAnalyticsTab();
        }
    });
});

document.getElementById('mdt-close-btn').addEventListener('click', () => {
    nuiPost('mdt:close');
});

// =========================================================================
// 3. CUSTOMER INVOICE & 4. DELIVERY CONFIRMATION
// =========================================================================
let selectedPaymentMethod = 'bank';
let invoiceCustomerName = '';
let invoiceSigned = false;
let invoiceSigning = false;

document.querySelectorAll('.pay-opt').forEach(btn => {
    btn.addEventListener('click', () => {
        selectedPaymentMethod = btn.dataset.method;
        document.querySelectorAll('.pay-opt').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
    });
});

document.getElementById('inv-signature-box').addEventListener('click', () => {
    if (invoiceSigned || invoiceSigning || !invoiceCustomerName) return;
    invoiceSigning = true;

    const box = document.getElementById('inv-signature-box');
    const prompt = document.getElementById('inv-signature-prompt');
    const sigEl = document.getElementById('inv-signature-text');
    const sigLine = document.getElementById('inv-sig-line');

    prompt.classList.add('hidden');
    sigEl.classList.remove('hidden');
    sigEl.innerHTML = '';

    const chars = Array.from(invoiceCustomerName);
    const stepMs = 55;
    chars.forEach((ch, idx) => {
        const span = document.createElement('span');
        span.className = ch === ' ' ? 'sig-char space' : 'sig-char';
        span.textContent = ch === ' ' ? '\u00A0' : ch;
        span.style.animationDelay = `${idx * stepMs}ms`;
        sigEl.appendChild(span);
    });

    requestAnimationFrame(() => {
        sigLine.classList.add('drawn');
    });

    const totalTime = Math.max(350, chars.length * stepMs + 220);
    setTimeout(() => {
        invoiceSigning = false;
        invoiceSigned = true;
        box.classList.add('signed');
        document.getElementById('inv-accept-btn').disabled = false;
    }, totalTime);
});

document.getElementById('inv-accept-btn').addEventListener('click', () => {
    if (!invoiceSigned) return;
    nuiPost('invoice:respond', { accepted: true, paymentMethod: selectedPaymentMethod });
});

document.getElementById('inv-decline-btn').addEventListener('click', () => {
    nuiPost('invoice:respond', { accepted: false, paymentMethod: selectedPaymentMethod });
});

document.getElementById('del-conf-cancel').addEventListener('click', () => {
    document.getElementById('delivery-confirm-app').classList.add('hidden');
    nuiPost('delivery:closeConfirm');
});

document.getElementById('del-conf-submit').addEventListener('click', () => {
    document.getElementById('delivery-confirm-app').classList.add('hidden');
    nuiPost('delivery:confirmUnload');
});

document.getElementById('cin-skip-btn').addEventListener('click', () => {
    nuiPost('cinematic:skip');
});

// Escape key closes active UI
window.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') {
        if (!document.getElementById('showroom-app').classList.contains('hidden')) {
            nuiPost('showroom:close');
        } else if (!document.getElementById('mdt-app').classList.contains('hidden')) {
            nuiPost('mdt:close');
        } else if (!document.getElementById('delivery-confirm-app').classList.contains('hidden')) {
            document.getElementById('delivery-confirm-app').classList.add('hidden');
            nuiPost('delivery:closeConfirm');
        }
    }
});

// =========================================================================
// NUI MESSAGE ROUTER
// =========================================================================
window.addEventListener('message', (event) => {
    const msg = event.data;
    if (!msg || !msg.action) return;

    if (msg.action === 'closeAll') {
        hideAllMainViews();
        return;
    }

    if (msg.action === 'openShowroom') {
        hideAllMainViews();
        const d = msg.data;
        if (d.currency) currencyCfg = d.currency;
        ShowroomState.vehicles = d.vehicles || [];
        ShowroomState.categories = d.categories || [];
        ShowroomState.colors = d.colors || [];
        ShowroomState.selectedCategory = 'All';
        ShowroomState.search = '';
        ShowroomState.selectedVehicle = ShowroomState.vehicles[0] || null;
        ShowroomState.selectedColor = ShowroomState.colors[0] || null;
        ShowroomState.autoRotate = true;

        document.getElementById('sr-dealership-name').textContent = d.dealership.label;
        document.getElementById('sr-search').value = '';
        document.getElementById('sr-autorotate-btn').classList.add('active');

        renderShowroomCategories();
        renderShowroomVehicles();
        renderShowroomColors();
        if (ShowroomState.selectedVehicle) updateShowroomPanel(ShowroomState.selectedVehicle);
        if (d.initialSpecs) applyShowroomSpecs(d.initialSpecs);

        document.getElementById('showroom-app').classList.remove('hidden');
    } else if (msg.action === 'openMdt') {
        hideAllMainViews();
        const d = msg.data;
        if (d.currency) currencyCfg = d.currency;
        MdtState.dealership = d.dealership;
        MdtState.permissions = d.permissions || {};
        MdtState.colors = d.colors || [];
        MdtState.cart = {};

        setupMdtPermissions();
        renderMdtHome(d.home);

        const pill = document.getElementById('home-active-delivery-pill');
        if (d.activeDelivery) {
            document.getElementById('home-active-uid').textContent = d.activeDelivery.deliveryUid;
            document.getElementById('home-active-status').textContent = d.activeDelivery.status;
            pill.classList.remove('hidden');
        } else {
            pill.classList.add('hidden');
        }

        // Reset to requested initial tab (default: home)
        const startTab = d.initialTab || 'home';
        const targetBtn = document.querySelector(`.mdt-nav-item[data-tab="${startTab}"]`);
        if (targetBtn && startTab !== 'home') {
            targetBtn.click();
        } else {
            document.querySelectorAll('.mdt-nav-item').forEach(b => b.classList.remove('active'));
            document.querySelector('.mdt-nav-item[data-tab="home"]').classList.add('active');
            document.querySelectorAll('.mdt-tab').forEach(t => t.classList.remove('active'));
            document.getElementById('tab-home').classList.add('active');
        }

        document.getElementById('mdt-app').classList.remove('hidden');
    } else if (msg.action === 'openInvoice') {
        hideAllMainViews();
        const d = msg.data;
        document.getElementById('inv-dealership').textContent = d.dealershipLabel;
        document.getElementById('inv-dealer-row').textContent = d.dealershipLabel;
        document.getElementById('inv-car-name').textContent = d.vehicleLabel;
        document.getElementById('inv-car-color').textContent = d.colorName;
        document.getElementById('inv-salesman').textContent = d.salesmanName;
        document.getElementById('inv-price').textContent = formatMoney(d.price);

        invoiceCustomerName = d.customerName || 'Customer';
        invoiceSigned = false;
        invoiceSigning = false;
        document.getElementById('inv-signature-box').classList.remove('signed');
        document.getElementById('inv-signature-prompt').classList.remove('hidden');
        document.getElementById('inv-signature-text').classList.add('hidden');
        document.getElementById('inv-signature-text').innerHTML = '';
        document.getElementById('inv-sig-line').classList.remove('drawn');
        document.getElementById('inv-accept-btn').disabled = true;

        selectedPaymentMethod = 'bank';
        document.querySelectorAll('.pay-opt').forEach(b => b.classList.toggle('active', b.dataset.method === 'bank'));
        document.getElementById('invoice-app').classList.remove('hidden');
    } else if (msg.action === 'openDeliveryConfirm') {
        const d = msg.data;
        document.getElementById('del-conf-uid').textContent = d.deliveryUid;
        document.getElementById('del-conf-dealer').textContent = d.dealershipLabel;
        document.getElementById('del-conf-list').innerHTML = (d.items || []).map(i => `
            <div class="cart-item">
                <span>${escapeHtml(i.label)}</span>
                <strong>x${i.quantity}</strong>
            </div>
        `).join('');
        document.getElementById('delivery-confirm-app').classList.remove('hidden');
    } else if (msg.action === 'showTestDriveHud') {
        document.getElementById('td-veh-name').textContent = `${msg.data.vehicleLabel} • Test Drive`;
        document.getElementById('td-timer').textContent = `${msg.data.remaining}s`;
        document.getElementById('testdrive-hud').classList.remove('hidden');
    } else if (msg.action === 'updateTestDriveHud') {
        document.getElementById('td-timer').textContent = `${msg.data.remaining}s`;
    } else if (msg.action === 'hideTestDriveHud') {
        document.getElementById('testdrive-hud').classList.add('hidden');
    } else if (msg.action === 'showCinematicOverlay') {
        document.getElementById('cin-veh-name').textContent = msg.data.vehicleLabel;
        document.getElementById('cin-plate').textContent = `PLATE: ${msg.data.plate}`;
        document.getElementById('cin-skip-btn').classList.toggle('hidden', !msg.data.allowSkip);
        document.getElementById('cinematic-overlay').classList.remove('hidden');
    } else if (msg.action === 'hideCinematicOverlay') {
        document.getElementById('cinematic-overlay').classList.add('hidden');
    } else if (msg.action === 'showLoadingOverlay') {
        document.getElementById('load-veh-name').textContent = msg.data.vehicleLabel;
        document.getElementById('load-progress').textContent = `${msg.data.loaded} / ${msg.data.total}`;
        document.getElementById('loading-overlay').classList.remove('hidden');
    } else if (msg.action === 'hideLoadingOverlay') {
        document.getElementById('loading-overlay').classList.add('hidden');
    } else if (msg.action === 'showHoldInteract') {
        document.getElementById('hold-label').textContent = msg.data.label || 'Interact';
        document.getElementById('hold-progress-ring').style.strokeDashoffset = 113.1;
        document.getElementById('hold-interact-ui').classList.remove('hidden');
    } else if (msg.action === 'updateHoldInteract') {
        const pct = Math.max(0, Math.min(1, Number(msg.data.progress) || 0));
        document.getElementById('hold-progress-ring').style.strokeDashoffset = 113.1 * (1 - pct);
    } else if (msg.action === 'hideHoldInteract') {
        document.getElementById('hold-interact-ui').classList.add('hidden');
    }
});
