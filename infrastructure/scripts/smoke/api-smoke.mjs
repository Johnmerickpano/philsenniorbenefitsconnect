// End-to-end API test. Runs ONLY against the isolated psbc_test keyspace via a
// throwaway backend container (see api-smoke-test.ps1). Never point it at production.
// usage: node api-smoke.mjs http://localhost:8081 <adminPassword>
const BASE = process.argv[2];
const ADMIN_PW = process.argv[3];
const NEW_PW = 'Smoke-New-Passw0rd-2026';
let jar = {};
let failures = 0;
const ok = (cond, label, extra = '') => {
  console.log(`${cond ? 'PASS' : 'FAIL'}  ${label}${extra ? '  ' + extra : ''}`);
  if (!cond) failures++;
};

async function call(method, path, body, { headers = {}, raw = false } = {}) {
  const h = { 'X-PSBC-Client': 'smoke', ...headers };
  const cookie = Object.entries(jar).map(([k, v]) => `${k}=${v}`).join('; ');
  if (cookie) h.Cookie = cookie;
  let payload;
  if (body instanceof FormData) payload = body;
  else if (body !== undefined) { h['Content-Type'] = 'application/json'; payload = JSON.stringify(body); }
  const res = await fetch(BASE + path, { method, headers: h, body: payload });
  for (const c of res.headers.getSetCookie()) {
    const [pair] = c.split(';');
    const [k, v] = pair.split('=');
    if (/Max-Age=-1|Max-Age=0|1970/.test(c) || v === '') delete jar[k]; else jar[k] = v;
  }
  if (raw) return { status: res.status, buf: Buffer.from(await res.arrayBuffer()), headers: res.headers };
  const text = await res.text();
  let json; try { json = JSON.parse(text); } catch { json = text; }
  return { status: res.status, json };
}

// --- Auth ---
let r = await call('POST', '/api/v1/auth/login', { username: 'OSCA-0001', password: 'wrong-password' });
ok(r.status === 401, 'wrong password rejected', r.status);
r = await call('POST', '/api/v1/auth/login', { username: 'osca-0001', password: ADMIN_PW });
ok(r.status === 200 && jar.psbc_access && jar.psbc_refresh, 'login by staff ID (case-insensitive) sets httpOnly cookies');
ok(r.json.access_token === undefined, 'browser login response has no tokens in body');
ok(r.json.user?.must_change_password === true, 'first admin must change password');
r = await call('GET', '/api/v1/meta');
ok(r.status === 403, 'other APIs blocked until password changed', r.status);
r = await call('POST', '/api/v1/auth/change-password', { current_password: ADMIN_PW, new_password: NEW_PW });
ok(r.status === 200 && r.json.must_change_password === false, 'password changed');
r = await call('GET', '/api/v1/auth/me');
ok(r.status === 200 && r.json.staff_id === 'OSCA-0001' && r.json.role_label === 'OSCA Head', 'me returns name, role label, staff ID', JSON.stringify(r.json));
r = await fetch(BASE + '/api/v1/meta', { method: 'GET', headers: { Cookie: `psbc_access=${jar.psbc_access}` } });
ok(r.status === 200, 'GET with cookie works without client header');
r = await fetch(BASE + '/api/v1/registry', { method: 'POST', headers: { Cookie: `psbc_access=${jar.psbc_access}`, 'Content-Type': 'application/json' }, body: '{}' });
ok(r.status === 403, 'cookie POST without X-PSBC-Client rejected (CSRF)', r.status);

// --- Empty state ---
r = await call('GET', '/api/v1/dashboard/summary');
ok(r.status === 200 && r.json.total_records === 0 && r.json.flagged.total === 0, 'dashboard starts empty', JSON.stringify(r.json).slice(0, 160));
r = await call('GET', '/api/v1/meta');
ok(r.json.barangays?.length === 47, 'meta returns 47 barangays');

// --- Records ---
const rec = (o) => ({ osca_id: 'OSCA-2026-0001', last_name: 'Aquino', first_name: 'Teresita', middle_name: 'Bautista',
  birth_date: '1950-03-14', sex: 'FEMALE', civil_status: 'WIDOWED', barangay_code: 'mobod', ...o });
r = await call('POST', '/api/v1/registry', rec({ birth_date: '1990-01-01' }));
ok(r.status === 422 && r.json.fields?.birth_date, 'under-60 rejected with field error');
r = await call('POST', '/api/v1/registry', rec());
ok(r.status === 201 && r.json.duplicates_flagged === 0, 'record A created');
const idA = r.json.record?.beneficiary_id;
r = await call('POST', '/api/v1/registry', rec());
ok(r.status === 409, 'duplicate OSCA ID rejected');
r = await call('POST', '/api/v1/registry', rec({ osca_id: 'OSCA-2026-0002', middle_name: 'Villanueva', barangay_code: 'canubay' }));
ok(r.status === 201 && r.json.duplicates_flagged === 1, 'near-duplicate B flagged', JSON.stringify(r.json.duplicates_flagged));
r = await call('POST', '/api/v1/registry', rec({ osca_id: 'OSCA-2026-0003', last_name: 'Garcia', first_name: 'Ramon', middle_name: 'P', birth_date: '1958-07-01', sex: 'MALE', barangay_code: 'taboc-norte' }));
const idC = r.json.record?.beneficiary_id;
ok(r.status === 201 && r.json.duplicates_flagged === 0, 'record C created (no duplicate)');

r = await call('GET', '/api/v1/registry?page=1&page_size=2');
ok(r.status === 200 && r.json.total === 3 && r.json.data.length === 2 && r.json.total_pages === 2, 'registry paginates (3 records, 2 per page)');
ok(r.json.data[0].display_name && r.json.data[0].age >= 60, 'rows have name and computed age');
r = await call('GET', '/api/v1/registry?page=2&page_size=2');
ok(r.json.data.length === 1, 'page 2 has the last record');
r = await call('GET', '/api/v1/registry?barangay=mobod&status=ACTIVE');
ok(r.json.total === 1, 'barangay + status filter');
r = await call('GET', '/api/v1/search?q=aquino');
ok(r.json.data?.filter(x => x.kind === 'RECORD').length === 2, 'global search by name');
r = await call('GET', '/api/v1/search?q=osca-2026-0003');
ok(r.json.data?.[0]?.beneficiary_id === idC, 'global search by OSCA ID');
r = await call('GET', '/api/v1/search?q=taboc');
ok(r.json.data?.some(x => x.kind === 'BARANGAY'), 'global search by barangay');

// --- Review queue ---
r = await call('GET', '/api/v1/review/flags');
const dup = r.json.data?.[0];
ok(r.json.total === 1 && dup.flag_type === 'POSSIBLE_DUPLICATE' && dup.match_score >= 80 && dup.related, 'duplicate flag with match % and both records', dup?.match_score);
r = await call('POST', `/api/v1/review/flags/${dup.flag_id}/decision`, { action: 'NOT_DUPLICATE', remarks: 'Different persons, confirmed by barangay' });
ok(r.status === 200 && r.json.status === 'DISMISSED', 'not a duplicate');
r = await call('POST', '/api/v1/registry', rec({ osca_id: 'OSCA-2026-0004', middle_name: 'Villanueva', barangay_code: 'canubay', first_name: 'Teresita' }));
ok(r.json.duplicates_flagged >= 1, 'third similar record flagged against A/B');

r = await call('POST', `/api/v1/beneficiaries/${idA}/status`, { status: 'DECEASED', remarks: 'Reported by barangay', reported_by: 'Brgy. Mobod' });
ok(r.status === 202 && r.json.queued, 'deceased status change queued for review');
const deceasedFlag = r.json.flag_id;
r = await call('POST', `/api/v1/beneficiaries/${idA}/status`, { status: 'TRANSFERRED' });
ok(r.status === 409, 'second pending change rejected');
r = await call('GET', `/api/v1/registry?status=ACTIVE&barangay=mobod`);
ok(r.json.data[0]?.review_flag === 'DECEASED_VERIFICATION', 'row shows In review');
r = await call('POST', `/api/v1/review/flags/${deceasedFlag}/hold-payout`, { hold: true });
ok(r.status === 200 && r.json.beneficiary.payout_hold === true, 'payout held');
r = await call('PATCH', `/api/v1/review/flags/${deceasedFlag}/evidence`, { evidence: { PSA_DEATH_CERTIFICATE: 'VERIFIED', BARANGAY_REPORT: 'VERIFIED' } });
ok(r.status === 200 && r.json.evidence.PSA_DEATH_CERTIFICATE === 'VERIFIED', 'evidence recorded');
r = await call('POST', `/api/v1/review/flags/${deceasedFlag}/decision`, { action: 'APPROVE' });
ok(r.status === 200 && r.json.beneficiary.record_status === 'DECEASED', 'approval applies DECEASED');
r = await call('POST', `/api/v1/beneficiaries/${idC}/status`, { status: 'BEDRIDDEN_PROXY', remarks: 'stroke' });
ok(r.status === 200 && r.json.applied, 'non-verified status change applied immediately');
r = await call('POST', `/api/v1/beneficiaries/${idC}/status`, { status: 'ACTIVE' });

// --- Proxy registry ---
r = await call('POST', '/api/v1/proxies', { beneficiary_id: idC, rep_name: 'Ana Garcia', relationship: 'DAUGHTER', id_type: 'PhilSys National ID', id_number: '1234-5678-4471', beneficiary_condition: 'BEDRIDDEN', home_visit: true, doc_letter: 'VERIFIED', doc_id: 'VERIFIED', doc_med: 'SUBMITTED', doc_osca_id: 'VERIFIED', doc_relationship: 'VERIFIED', doc_photo: 'VERIFIED', doc_body_photo: 'VERIFIED' });
ok(r.status === 201 && r.json.verification_status === 'PENDING', 'proxy registered (pending)', JSON.stringify(r.json));
const repId = r.json.rep_id;
r = await call('GET', '/api/v1/proxies');
ok(r.json.data?.[0]?.id_masked === '••••4471' && !JSON.stringify(r.json).includes('1234-5678'), 'list shows masked ID only');
r = await call('GET', `/api/v1/proxies/${idC}/${repId}`);
ok(r.status === 200 && r.json.id_type === 'PhilSys National ID', 'restricted details available to staff', JSON.stringify(r.json));
r = await call('PATCH', `/api/v1/proxies/${idC}/${repId}`, { doc_med: 'VERIFIED' });
ok(r.status === 200 && r.json.verification_status === 'VERIFIED', 'docs verified -> VERIFIED', JSON.stringify(r.json));
r = await call('PATCH', `/api/v1/proxies/${idC}/${repId}`, { home_visit: false });
r = await call('GET', '/api/v1/proxies');
ok(r.json.total === 1, 'registry row survives same-partition update');
r = await call('GET', `/api/v1/registry/${idC}`);
ok(r.json.record.record_status === 'BEDRIDDEN_PROXY', 'registering proxy set Bedridden/Proxy');

// --- Payouts ---
const today = new Date(Date.now() + 8 * 3600e3);
const future = new Date(today.getTime() + 10 * 86400e3).toISOString().slice(0, 10);
r = await call('POST', '/api/v1/payouts', { payout_date: future, payout_time: '09:00', venue_name: 'Taboc Norte Covered Court', barangay_codes: ['taboc-norte', 'mobod'], amount: '3,000' });
ok(r.status === 201 && r.json.status === 'DRAFT' && r.json.amount === '3000.00', 'schedule created as draft', r.json.amount);
const sid = r.json.schedule_id;
let lookup = await call('POST', '/api/v1/public/lookup', { osca_id: 'osca-2026-0003', birth_date: '1958-07-01' }, { headers: { 'X-PSBC-Client': '' } });
ok(lookup.status === 200 && lookup.json.eligible && lookup.json.payout === null, 'lookup: eligible, draft NOT visible');
r = await call('POST', `/api/v1/payouts/${sid}/publish`);
ok(r.status === 200 && r.json.status === 'PUBLISHED', 'schedule published');
lookup = await call('POST', '/api/v1/public/lookup', { osca_id: 'OSCA-2026-0003', birth_date: '1958-07-01' });
ok(lookup.json.payout?.amount === '3000.00' && lookup.json.payout.venue_name && lookup.json.payout.time === '09:00', 'lookup shows published payout');
const keys = Object.keys(lookup.json).sort().join(',');
ok(keys === 'age,barangay,eligibility_reason,eligible,full_name,osca_id,payout,proxy', 'lookup returns only screen fields', keys);
r = await call('POST', `/api/v1/payouts/${sid}/claims`, { osca_id: 'OSCA-2026-0003', method: 'REPRESENTATIVE' });
ok(r.status === 201 && r.json.claims.REPRESENTATIVE === 1, 'proxy claim recorded', JSON.stringify(r.json));
r = await call('POST', `/api/v1/payouts/${sid}/claims`, { osca_id: 'OSCA-2026-0003', method: 'SELF' });
ok(r.status === 409, 'double claim rejected', JSON.stringify(r.json));

// --- Public lookup privacy ---
const anon = async (body) => { const res = await fetch(BASE + '/api/v1/public/lookup', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) }); return { status: res.status, json: await res.json() }; };
const wrongDob = await anon({ osca_id: 'OSCA-2026-0002', birth_date: '1950-01-01' });
const unknown = await anon({ osca_id: 'OSCA-9999-9999', birth_date: '1950-01-01' });
ok(wrongDob.status === 404 && unknown.status === 404 && wrongDob.json.error === unknown.json.error, 'wrong birthdate == unknown ID (no enumeration)');
let last;
for (let i = 0; i < 6; i++) last = await anon({ osca_id: 'OSCA-2026-0002', birth_date: '1950-01-0' + (i + 2) });
ok(last.status === 429, 'lookup rate-limited per OSCA ID', last.status);
const deceased = await anon({ osca_id: 'OSCA-2026-0001', birth_date: '1950-03-14' });
ok(deceased.status === 200 && deceased.json.eligible === false && deceased.json.payout === null, 'deceased record: not eligible, no payout');

// --- Exports, batch jobs ---
r = await call('GET', '/api/v1/exports/masterlist', undefined, { raw: true });
ok(r.status === 200 && r.buf.subarray(0, 2).toString() === 'PK', 'masterlist .xlsx exported', r.buf.length + ' bytes');
r = await call('GET', '/api/v1/exports/liquidation', undefined, { raw: true });
ok(r.status === 200 && r.buf.subarray(0, 2).toString() === 'PK', 'liquidation report exported');
r = await call('GET', '/api/v1/exports/proxy_registry', undefined, { raw: true });
ok(r.status === 200, 'restricted proxy export (staff)');
r = await call('GET', '/api/v1/imports/template', undefined, { raw: true });
ok(r.status === 200 && r.buf.subarray(0, 2).toString() === 'PK', 'import template');

// Import: valid row, invalid barangay, duplicate of record B, under-age.
const { buildWorkbook } = await import('./xlsx.mjs');
const wb = await buildWorkbook([
  ['OSCA ID', 'Last Name', 'First Name', 'Middle Name', 'Birth Date', 'Sex', 'Barangay'],
  ['OSCA-2026-0100', 'Bautista', 'Eduardo', 'L', '04/02/1937', 'M', 'Lower Lamac'],
  ['OSCA-2026-0101', 'Mendoza', 'Lourdes', 'A', '1951-05-05', 'F', 'Atlantis'],
  ['OSCA-2026-0102', 'Aquino', 'Teresita', 'V', '03/14/1950', 'F', 'Canubay'],
  ['OSCA-2026-0103', 'Young', 'Person', '', '2001-01-01', 'F', 'Poblacion 1'],
]);
const form = new FormData();
form.append('file', new Blob([wb]), 'Masterlist_Test.xlsx');
r = await call('POST', '/api/v1/imports', form);
ok(r.status === 201 && r.json.job.valid_rows === 1 && r.json.job.error_rows === 2 && r.json.job.duplicate_rows === 1, 'import validated before saving', JSON.stringify(r.json.job ?? r.json));
const batchId = r.json.job?.batch_id;
r = await call('GET', '/api/v1/dashboard/summary');
const before = r.json.total_records;
r = await call('POST', `/api/v1/imports/${batchId}/confirm`, { include_duplicates: false });
ok(r.status === 202, 'import confirmed');
for (let i = 0; i < 20; i++) { r = await call('GET', `/api/v1/imports/${batchId}`); if (r.json.job.status === 'COMPLETED') break; await new Promise(s => setTimeout(s, 300)); }
ok(r.json.job.status === 'COMPLETED', 'import completed', r.json.job.summary);
r = await call('GET', '/api/v1/dashboard/summary');
ok(r.json.total_records === before + 1, 'only the valid row was saved');
r = await call('POST', '/api/v1/imports', (() => { const f = new FormData(); f.append('file', new Blob([wb]), 'again.xlsx'); return f; })());
ok(r.status === 409, 'same file cannot be imported twice');
r = await call('GET', '/api/v1/batch-jobs');
ok(r.json.data?.length >= 4 && r.json.data.some(j => j.job_type === 'IMPORT') && r.json.data.some(j => j.job_type === 'EXPORT'), 'recent batch jobs list imports and exports');

// --- Dashboard summary ---
r = await call('GET', '/api/v1/dashboard/summary');
ok(r.json.total_records === 5 && r.json.added_this_quarter === 5 && r.json.representative_claims.total === 1, 'live metrics', JSON.stringify(r.json));

// --- Staff & roles ---
r = await call('POST', '/api/v1/staff', { staff_id: 'OSCA-0142', full_name: 'Test Records Officer', email: 'ro@example.test', role: 'OSCA_STAFF', temporary_password: 'Temp-Passw0rd-142' });
ok(r.status === 201, 'admin creates Records Officer');
const roId = r.json.user_id;
r = await call('PATCH', `/api/v1/staff/${(await call('GET', '/api/v1/auth/me')).json.user_id}`, { is_active: false });
ok(r.status === 400, 'admin cannot deactivate self');
const adminJar = jar; jar = {};
r = await call('POST', '/api/v1/auth/login', { username: 'ro@example.test', password: 'Temp-Passw0rd-142' });
ok(r.status === 200 && r.json.user.role_label === 'Administrative Staff', 'Records Officer logs in by email', JSON.stringify(r.json));
await call('POST', '/api/v1/auth/change-password', { current_password: 'Temp-Passw0rd-142', new_password: 'Officer-Passw0rd-142' });
r = await call('GET', '/api/v1/staff');
ok(r.status === 403, 'Records Officer blocked from Staff Access (backend)');
r = await call('GET', '/api/v1/settings');
ok(r.status === 403, 'Records Officer blocked from Settings (backend)');
r = await call('GET', `/api/v1/proxies/${idC}/${repId}`);
ok(r.status === 200, 'Records Officer may view proxy details');
r = await call('POST', '/api/v1/auth/logout');
ok(r.status === 204 && !jar.psbc_access, 'logout clears cookies');
r = await call('GET', '/api/v1/auth/me');
ok(r.status === 401, 'after logout: 401');
for (let i = 0; i < 5; i++) r = await call('POST', '/api/v1/auth/login', { username: 'OSCA-0142', password: 'nope' + i });
ok(r.status === 423, 'lockout after repeated failures', r.status);
jar = adminJar;
r = await call('PATCH', `/api/v1/staff/${roId}`, { is_active: false });
ok(r.status === 200 && r.json.is_active === false, 'admin deactivates staff');

// --- Audit ---
const day = new Date(Date.now() + 8 * 3600e3).toISOString().slice(0, 10);
r = await call('GET', `/api/v1/audit?date=${day}&page_size=200`);
const actions = new Set(r.json.data?.map(e => e.action));
for (const a of ['LOGIN_SUCCESS', 'LOGIN_FAILED', 'LOGOUT', 'PASSWORD_CHANGE', 'PROXY_VIEW_DETAILS', 'EXPORT_PROXY_REGISTRY', 'PUBLIC_LOOKUP', 'REVIEW_DECISION', 'STAFF_CREATE'])
  ok(actions.has(a), `audit contains ${a}`);
ok(r.json.data.some(e => e.actor_name === 'Test Records Officer'), 'audit rows resolve actor names');

console.log(failures ? `\n${failures} FAILED` : '\nALL PASSED');
process.exit(failures ? 1 : 0);
