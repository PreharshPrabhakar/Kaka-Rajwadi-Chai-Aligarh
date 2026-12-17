function showFranchisePage(page) {
  document.querySelectorAll('[data-franchise-page]').forEach(panel => { panel.hidden = panel.dataset.franchisePage !== page; });
  document.querySelectorAll('[data-franchise-tab]').forEach(button => button.classList.toggle('active', button.dataset.franchiseTab === page));
  if (page === 'home') { loadFranchiseOwnerRequests(); loadFranchiseOutlets(); }
  if (page === 'customer') loadFranchiseMenuItems();
  if (page === 'analysis') loadFranchiseAnalysis();
}

async function enterFranchiseDashboard(user) {
  const { data, error } = await supabaseClient.from('franchise_admins').select('user_id').eq('user_id', user.id).maybeSingle();
  if (error || !data) {
    document.getElementById('franchiseLoginError').textContent = 'Is account ko franchise portal ka access nahi mila.';
    await supabaseClient.auth.signOut();
    return false;
  }
  document.getElementById('franchiseLoginError').textContent = '';
  document.getElementById('franchiseAdminLabel').textContent = user.email || '';
  document.getElementById('franchiseLoginPanel').hidden = true;
  document.getElementById('franchiseDashboard').hidden = false;
  document.getElementById('franchiseLogoutButton').hidden = false;
  document.getElementById('franchiseApp').classList.add('logged-in');
  showFranchisePage('home');
  return true;
}

document.getElementById('franchiseLoginForm').addEventListener('submit', async event => {
  event.preventDefault();
  const errorEl = document.getElementById('franchiseLoginError');
  errorEl.textContent = '';
  if (!sharedBackend) { errorEl.textContent = 'Franchise portal ke liye Supabase setup zaroori hai.'; return; }
  const email = document.getElementById('franchiseLoginEmail').value.trim().toLowerCase();
  const password = document.getElementById('franchiseLoginPassword').value;
  const { data, error } = await supabaseClient.auth.signInWithPassword({ email, password });
  if (error) { errorEl.textContent = error.message; return; }
  await enterFranchiseDashboard(data.user);
});

async function logoutFranchiseAdmin() {
  await supabaseClient.auth.signOut();
  document.getElementById('franchiseApp').classList.remove('logged-in', 'mobile-menu-open');
  document.getElementById('franchiseNavToggle').setAttribute('aria-expanded', 'false');
  document.getElementById('franchiseLoginPanel').hidden = false;
  document.getElementById('franchiseDashboard').hidden = true;
  document.getElementById('franchiseLogoutButton').hidden = true;
  document.getElementById('franchiseLoginPassword').value = '';
}

function franchiseText(value) {
  return String(value ?? '').replace(/[&<>"']/g, character => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[character]));
}

async function loadFranchiseOwnerRequests() {
  const host = document.getElementById('franchiseOwnerRequests');
  const { data, error } = await supabaseClient.from('owner_profiles').select('user_id,login_id,owner_name,owner_phone,outlet,approval_status,created_at').eq('approval_status', 'pending').order('created_at', { ascending: true });
  host.replaceChildren();
  if (error) { host.innerHTML = '<div class="franchise-empty">Requests load nahi huin. Franchise SQL migration check karein.</div>'; return; }
  if (!data?.length) { host.innerHTML = '<div class="franchise-empty">Abhi koi pending owner request nahi hai.</div>'; return; }
  data.forEach(request => {
    const row = document.createElement('article'); row.className = 'franchise-row';
    const info = document.createElement('div'), title = document.createElement('strong'), detail = document.createElement('p');
    title.textContent = request.owner_name || request.login_id || 'New outlet owner'; detail.className = 'owner-muted';
    detail.textContent = `${request.login_id || 'Login ID missing'} · ${request.outlet} · ${request.owner_phone || 'Phone not given'} · ${new Date(request.created_at).toLocaleString()}`; info.append(title, detail);
    const actions = document.createElement('div'); actions.className = 'owner-order-actions';
    [['Approve', 'approved'], ['Decline', 'declined']].forEach(([label, status]) => {
      const button = document.createElement('button'); button.type = 'button'; button.textContent = label;
      if (status === 'approved') button.className = 'primary';
      button.addEventListener('click', () => setFranchiseOwnerStatus(request.user_id, status)); actions.appendChild(button);
    });
    row.append(info, actions); host.appendChild(row);
  });
}

async function setFranchiseOwnerStatus(userId, status) {
  const { error } = await supabaseClient.rpc('set_franchise_owner_approval', { owner_user_id: userId, new_status: status });
  if (error) { alert(`Owner request update nahi hua: ${error.message}`); return; }
  await Promise.all([loadFranchiseOwnerRequests(), loadFranchiseOutlets()]);
}

async function saveFranchiseOwnerDetails(userId, displayName, phoneNumber) {
  const { error } = await supabaseClient.rpc('update_franchise_owner_details', { owner_user_id: userId, display_name: displayName, phone_number: phoneNumber });
  if (error) { alert(`Owner details save nahi hue: ${error.message}`); return; }
  await loadFranchiseOutlets();
}

async function loadFranchiseOutlets() {
  const host = document.getElementById('franchiseOutletList');
  const [{ data, error }, { data: owners, error: ownersError }] = await Promise.all([
    supabaseClient.from('outlets').select('name,address,is_active,is_deleted,created_at').eq('is_deleted', false).order('created_at', { ascending: true }),
    supabaseClient.from('owner_profiles').select('user_id,login_id,owner_name,owner_phone,outlet,approval_status,created_at').order('created_at', { ascending: true })
  ]);
  host.replaceChildren();
  if (error || ownersError) { host.innerHTML = `<div class="franchise-empty">Outlet ya owner details load nahi hui: ${franchiseText(error?.message || ownersError?.message || '')}</div>`; return; }
  if (!data?.length) { host.innerHTML = '<div class="franchise-empty">Koi outlet add nahi hai.</div>'; return; }
  const ownersByOutlet = new Map();
  (owners || []).forEach(owner => { const list = ownersByOutlet.get(owner.outlet) || []; list.push(owner); ownersByOutlet.set(owner.outlet, list); });
  data.forEach(outlet => {
    const row = document.createElement('article'); row.className = 'franchise-row';
    const info = document.createElement('div'), title = document.createElement('strong'), address = document.createElement('p');
    title.textContent = outlet.name; address.className = 'owner-muted'; address.textContent = `${outlet.address} · ${outlet.is_active ? 'Active' : 'Hidden from customers'}`; info.append(title, address);
    const linkedOwners = ownersByOutlet.get(outlet.name) || [], ownerList = document.createElement('div'); ownerList.className = 'franchise-owner-list';
    if (!linkedOwners.length) { const empty = document.createElement('small'); empty.className = 'owner-muted'; empty.textContent = 'Abhi koi owner account nahi hai.'; ownerList.appendChild(empty); }
    linkedOwners.forEach(owner => {
      const account = document.createElement('div'); account.className = 'franchise-owner-account';
      const details = document.createElement('div'); details.className = 'franchise-owner-account-info';
      const ownerName = document.createElement('strong'); ownerName.textContent = owner.owner_name || owner.login_id || 'Outlet owner';
      const ownerContact = document.createElement('small'); ownerContact.textContent = `${owner.login_id || 'Login ID missing'} · ${owner.owner_phone || 'Phone not given'} · ${new Date(owner.created_at).toLocaleDateString()}`;
      const ownerStatus = document.createElement('span'); ownerStatus.className = 'franchise-owner-status'; ownerStatus.textContent = owner.approval_status;
      details.append(ownerName, ownerContact); account.append(details, ownerStatus);
      const controls = document.createElement('div'); controls.className = 'franchise-owner-controls';
      if (owner.approval_status === 'approved' || owner.approval_status === 'restricted') {
        const control = document.createElement('button'); control.type = 'button'; control.className = owner.approval_status === 'approved' ? 'franchise-delete-button' : 'owner-switch';
        control.textContent = owner.approval_status === 'approved' ? 'Temporarily restrict' : 'Restore access';
        control.addEventListener('click', () => setFranchiseOwnerStatus(owner.user_id, owner.approval_status === 'approved' ? 'restricted' : 'approved'));
        controls.appendChild(control);
      }
      const editButton = document.createElement('button'); editButton.type = 'button'; editButton.className = 'owner-switch'; editButton.textContent = 'Edit details';
      const editForm = document.createElement('form'); editForm.className = 'franchise-owner-edit'; editForm.hidden = true;
      const editName = document.createElement('input'); editName.value = owner.owner_name || ''; editName.maxLength = 80; editName.placeholder = 'Owner name'; editName.required = true; editName.setAttribute('aria-label', 'Owner name');
      const editPhone = document.createElement('input'); editPhone.value = owner.owner_phone || ''; editPhone.maxLength = 20; editPhone.placeholder = 'Phone number'; editPhone.setAttribute('aria-label', 'Phone number');
      const saveDetails = document.createElement('button'); saveDetails.type = 'submit'; saveDetails.className = 'primary'; saveDetails.textContent = 'Save';
      editButton.addEventListener('click', () => { editForm.hidden = !editForm.hidden; });
      editForm.addEventListener('submit', event => { event.preventDefault(); saveFranchiseOwnerDetails(owner.user_id, editName.value.trim(), editPhone.value.trim()); });
      controls.appendChild(editButton); account.appendChild(controls); ownerList.append(account, editForm);
      editForm.append(editName, editPhone, saveDetails);
    });
    info.appendChild(ownerList);
    const button = document.createElement('button'); button.type = 'button'; button.textContent = outlet.is_active ? 'Hide outlet' : 'Show outlet';
    button.className = outlet.is_active ? 'owner-switch' : 'primary'; button.addEventListener('click', () => setFranchiseOutletActive(outlet.name, !outlet.is_active));
    const remove = document.createElement('button'); remove.type = 'button'; remove.className = 'franchise-delete-button'; remove.textContent = 'Delete'; remove.addEventListener('click', () => deleteFranchiseOutlet(outlet.name, linkedOwners));
    const actions = document.createElement('div'); actions.className = 'franchise-row-actions'; actions.append(button, remove);
    row.append(info, actions); host.appendChild(row);
  });
}

document.getElementById('franchiseAddOutletForm').addEventListener('submit', async event => {
  event.preventDefault();
  const message = document.getElementById('franchiseOutletMessage'), name = document.getElementById('newOutletName').value.trim(), address = document.getElementById('newOutletAddress').value.trim();
  message.textContent = '';
  const { error } = await supabaseClient.from('outlets').insert({ name, address, is_active: true });
  if (error) { message.textContent = 'Outlet add nahi hua. Naam unique rakhein.'; return; }
  event.target.reset(); message.textContent = 'Outlet add ho gaya.'; await loadFranchiseOutlets(); await loadPublicOutlets();
});

async function setFranchiseOutletActive(name, is_active) {
  const { error } = await supabaseClient.from('outlets').update({ is_active }).eq('name', name);
  if (error) { alert('Outlet update nahi hua.'); return; }
  await loadFranchiseOutlets(); await loadPublicOutlets();
}

async function deleteFranchiseOutlet(name, owners = []) {
  const ownerWarning = owners.length ? ` Iske ${owners.length} owner login account permanently delete honge.` : '';
  if (!confirm(`${name} outlet permanently delete karein?${ownerWarning} Purane orders aur feedback history mein rahenge.`)) return;
  const { error } = await supabaseClient.rpc('delete_franchise_outlet', { outlet_name: name });
  if (error) { alert(`Outlet delete nahi hua: ${error.message}`); return; }
  await loadFranchiseOutlets(); await loadPublicOutlets();
}

function franchiseMenuInput(labelText, value, type = 'text') {
  const label = document.createElement('label'); label.textContent = labelText;
  const input = document.createElement('input'); input.type = type; input.value = value ?? '';
  if (type === 'number') { input.min = '0'; input.max = '10000'; }
  label.appendChild(input); return { label, input };
}

async function loadFranchiseMenuItems() {
  const host = document.getElementById('franchiseMenuList');
  const { data, error } = await supabaseClient.from('menu_items').select('*').order('sort_order', { ascending: true });
  host.replaceChildren();
  if (error) { host.innerHTML = '<div class="franchise-empty">Menu load nahi hua. Franchise SQL migration check karein.</div>'; return; }
  if (!data?.length) { host.innerHTML = '<div class="franchise-empty">Menu items available nahi hain.</div>'; return; }
  data.forEach(item => {
    const row = document.createElement('div'); row.className = 'franchise-menu-row';
    const name = franchiseMenuInput('Item name', item.name_en), hindi = franchiseMenuInput('Hindi name', item.name_hi);
    const price = franchiseMenuInput('Price (₹)', item.price, 'number'), description = franchiseMenuInput('Description', item.description);
    const categoryLabel = document.createElement('label'); categoryLabel.textContent = 'Category';
    const category = document.createElement('select');
    [['chai', 'Chai & Coffee'], ['snacks', 'Snacks']].forEach(([value, label]) => { const option = document.createElement('option'); option.value = value; option.textContent = label; category.appendChild(option); });
    category.value = item.category; categoryLabel.appendChild(category);
    const activeLabel = document.createElement('label'); activeLabel.className = 'active-choice';
    const active = document.createElement('input'); active.type = 'checkbox'; active.checked = item.is_active; activeLabel.append(active, document.createTextNode('Visible'));
    const save = document.createElement('button'); save.className = 'primary'; save.type = 'button'; save.textContent = 'Save';
    save.addEventListener('click', () => saveFranchiseMenuItem(item.id, { name: name.input.value.trim(), hindi: hindi.input.value.trim(), price: Number(price.input.value), description: description.input.value.trim(), category: category.value, is_active: active.checked }));
    const remove = document.createElement('button'); remove.className = 'franchise-delete-button'; remove.type = 'button'; remove.textContent = 'Delete'; remove.addEventListener('click', () => deleteFranchiseMenuItem(item.id, item.name_en));
    const actions = document.createElement('div'); actions.className = 'franchise-menu-actions'; actions.append(save, remove);
    [name.label, hindi.label, categoryLabel, price.label, description.label, activeLabel, actions].forEach(element => row.appendChild(element)); host.appendChild(row);
  });
}

async function saveFranchiseMenuItem(id, values) {
  if (!values.name || !Number.isFinite(values.price) || values.price < 0) { alert('Item name aur valid price daalein.'); return; }
  const { error } = await supabaseClient.from('menu_items').update({ name_en: values.name, name_hi: values.hindi, price: values.price, description: values.description, category: values.category, is_active: values.is_active, updated_at: new Date().toISOString() }).eq('id', id);
  if (error) { alert('Menu update nahi hua. Item name unique hona chahiye.'); return; }
  await loadFranchiseMenuItems(); await loadPublicMenu();
}

async function deleteFranchiseMenuItem(id, name) {
  if (!confirm(`${name} ko customer menu se permanently delete karein?`)) return;
  const { error } = await supabaseClient.from('menu_items').delete().eq('id', id);
  if (error) { alert('Menu item delete nahi hua. Franchise permissions check karein.'); return; }
  await loadFranchiseMenuItems(); await loadPublicMenu();
}

document.getElementById('franchiseAddMenuForm').addEventListener('submit', async event => {
  event.preventDefault();
  const message = document.getElementById('franchiseMenuMessage');
  const name = document.getElementById('addMenuName').value.trim(), hindi = document.getElementById('addMenuHindi').value.trim();
  const category = document.getElementById('addMenuCategory').value, price = Number(document.getElementById('addMenuPrice').value), description = document.getElementById('addMenuDescription').value.trim();
  message.textContent = '';
  const { error } = await supabaseClient.from('menu_items').insert({ name_en: name, name_hi: hindi, category, price, description, is_active: true, sort_order: Math.floor(Date.now() / 1000) % 2000000000 });
  if (error) { message.textContent = 'Item add nahi hua. Naam unique aur price valid rakhein.'; return; }
  event.target.reset(); message.textContent = 'Menu item add ho gaya.'; await loadFranchiseMenuItems(); await loadPublicMenu();
});

async function loadFranchiseAnalysis() {
  const host = document.getElementById('franchiseAnalysis'); host.innerHTML = '<div class="franchise-empty">Analysis load ho raha hai…</div>';
  const [{ data: orders, error: ordersError }, { data: feedback, error: feedbackError }, { data: outlets }] = await Promise.all([
    supabaseClient.from('orders').select('outlet,total,status,payment_status,items,created_at'),
    supabaseClient.from('customer_feedback').select('outlet,rating'),
    supabaseClient.from('outlets').select('name,is_active,is_deleted')
  ]);
  if (ordersError || feedbackError) { host.innerHTML = '<div class="franchise-empty">Analysis load nahi hua. Franchise permissions ya SQL migration check karein.</div>'; return; }
  const all = orders || [], paid = all.filter(row => ['Paid', 'Paid (Demo)', 'Demo paid'].includes(row.payment_status));
  const revenue = paid.reduce((sum, row) => sum + (Number(row.total) || 0), 0), ratings = feedback || [];
  const average = ratings.length ? ratings.reduce((sum, row) => sum + Number(row.rating || 0), 0) / ratings.length : 0;
  const itemSales = {};
  paid.forEach(order => (order.items || []).forEach(item => { itemSales[item.name] = (itemSales[item.name] || 0) + (Number(item.qty) || 0); }));
  const outletMap = new Map((outlets || []).map(outlet => [outlet.name, { ...outlet, deleted: Boolean(outlet.is_deleted) }]));
  [...all.map(order => order.outlet), ...ratings.map(row => row.outlet)].filter(Boolean).forEach(name => { if (!outletMap.has(name)) outletMap.set(name, { name, is_active: false, deleted: true }); });
  const outletRows = [...outletMap.values()].map(outlet => {
    const rows = all.filter(order => order.outlet === outlet.name), outletPaid = rows.filter(order => ['Paid', 'Paid (Demo)', 'Demo paid'].includes(order.payment_status));
    const amount = outletPaid.reduce((sum, row) => sum + (Number(row.total) || 0), 0);
    const outletRatings = ratings.filter(row => row.outlet === outlet.name), outletAverage = outletRatings.length ? outletRatings.reduce((sum, row) => sum + Number(row.rating || 0), 0) / outletRatings.length : 0;
    const outletState = outlet.deleted ? ' · Deleted (history)' : outlet.is_active ? '' : ' · Hidden';
    return `<div class="sales-row"><span>${franchiseText(outlet.name)}${outletState} · ${rows.length} orders · ${outletAverage.toFixed(1)} ★ (${outletRatings.length})</span><span>₹${amount.toLocaleString('en-IN')}</span></div>`;
  }).join('');
  const itemRows = Object.entries(itemSales).sort((a, b) => b[1] - a[1]).map(([name, qty]) => `<div class="sales-row"><span>${franchiseText(name)}</span><span>${qty} sold</span></div>`).join('');
  host.innerHTML = `<div class="franchise-stat-grid"><div class="franchise-stat"><strong>${all.length}</strong><span>Total orders</span></div><div class="franchise-stat"><strong>₹${revenue.toLocaleString('en-IN')}</strong><span>Demo paid income</span></div><div class="franchise-stat"><strong>${average.toFixed(1)} ★</strong><span>${ratings.length} feedback ratings</span></div><div class="franchise-stat"><strong>${(outlets || []).filter(outlet => outlet.is_active && !outlet.is_deleted).length}</strong><span>Active outlets</span></div></div><div class="franchise-grid"><section class="owner-panel"><h3>Outlet performance</h3>${outletRows || '<p class="owner-muted">Outlet data nahi hai.</p>'}</section><section class="owner-panel"><h3>Items sold</h3>${itemRows || '<p class="owner-muted">Abhi paid orders nahi aaye.</p>'}</section></div>`;
}

async function bootFranchisePortal() {
  if (new URLSearchParams(location.search).get('mode') !== 'franchise') return;
  if (!sharedBackend) { document.getElementById('franchiseLoginError').textContent = 'Pehle Supabase franchise SQL setup run karein.'; return; }
  const { data } = await supabaseClient.auth.getSession();
  if (data.session) await enterFranchiseDashboard(data.session.user);
}

bootFranchisePortal();
