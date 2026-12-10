# Plan: Online proxy (authorized representative) registration

Branch: `feature/online-proxy-registration` (from `ui-redesign-philsenior`, commit `8ebe1c3`).
Status: **Implemented** (backend, dashboard and mobile app). The sections below are the original Phase 1 plan.

## 1. What the code does today (checked)

The brief's description is correct. The code also shows a few more details:

| Area | What I found |
|---|---|
| Registration | Staff only. `POST /api/v1/proxies` calls `proxy.Register` (`backend/internal/proxy/proxy.go:408`). It writes `representatives_by_beneficiary` and the `proxy_registry` projection in one logged batch, writes the audit entry `PROXY_REGISTER`, and moves the record to `BEDRIDDEN_PROXY` through the review service. |
| Limit | `MaxPerBeneficiary = 3` (`proxy.go:46`). It is checked in `Register` and shown through `GET /proxies/capacity`. |
| Registry status | `DeriveVerification` returns `VERIFIED` / `PENDING` / `INCOMPLETE`. A second field, `auth_status`, holds `PENDING` / `VERIFIED` / `REVOKED`. |
| Relationships | `SPOUSE, SON, DAUGHTER, GRANDCHILD, SIBLING, NIECE, NEPHEW, IN_LAW, OTHER_RELATIVE, CAREGIVER, NEIGHBOR, OTHER`. The list has **no PARENT** value, and `IN_LAW` doesn't say which in-law. |
| Rep coverage | Nothing checks it. No table lets you look up representatives by person. |
| Public lookup | `public.Lookup` (`backend/internal/public/lookup.go`) has a lockout per OSCA ID (HMAC hash, 1 m / 5 m / 1 h), with `LOOKUP_MAX_PER_OSCA_ID` defaulting to 5. Its doc comment promises **"no representative data"** in the response. Adding the proxy status changes that promise (see Q4). |
| App screens | After lookup, the app opens **`result_screen.dart`**, not the home screen. That screen already has a static `_ProxyGuidance` checklist. The new Representative card belongs there, and it replaces the checklist. |
| Bell | `notifications.Sources` is a set of plain functions, so a new source is easy to add. |
| Reference numbers | `id_sequences` (LWT) already exists, and I can reuse it for `PRX-2026-00123`. |
| Backup | `backend/internal/backup/schema.go` lists every table. The new tables must be added there, or backup and restore will skip them. |

## 2. New database objects: `backend/migrations/014_proxy_requests.cql` (additions only)

```
proxy_requests_by_id            (request_id)  full request: reference_no, beneficiary_id, snapshot of senior
                                              name/OSCA ID/barangay, condition, condition_details, home_visit,
                                              rep_name, relationship, rep_mobile, id_type, id_number_last4,
                                              rep_key, status, source, staff_note, decided_by, decided_at,
                                              submitted_at, updated_at, rep_id (set once verified)
proxy_requests_by_status        ((status), submitted_at DESC, request_id)   list + tab counts + filters
proxy_requests_by_beneficiary   ((beneficiary_id), request_id DESC)         latest request for the app
proxy_request_events            ((request_id), event_id)                    timeline: submitted / incomplete
                                                                            (note) / resubmitted / verified / denied
proxy_requests_by_reference     (reference_no) -> request_id
representatives_by_rep_key      ((rep_key), beneficiary_id, rep_id)         "covers at most 2 seniors" check
ALTER representatives_by_beneficiary ADD (source text, request_id uuid, rep_key text,
                                          doc_photo text, letter_is_spa boolean)
ALTER proxy_registry ADD (source text, doc_photo text)
```

On older rows, empty `source` means **Walk-in**, and empty `doc_photo` means "not recorded". This works the same way `Docs` treats empty values today.

## 3. Statuses, and keeping the two kinds of "Verified" apart

- The **request status** (the online review) lives only in the new tables: `FOR_REVIEW → VERIFIED | INCOMPLETE | DENIED`. `INCOMPLETE` goes back to `FOR_REVIEW` when the senior resubmits.
- When staff mark a request **VERIFIED**, the backend creates the registry row automatically (`source = APP`, every document `MISSING`). The existing document check then takes over.
- The **document status** keeps its current codes, but the UI shows them under different labels:
  - registry `INCOMPLETE` → **"Awaiting documents"**
  - registry `PENDING` → **"Documents being checked"**
  - registry `VERIFIED` → **"Active"**

  The request page uses the labels "Request: For review / Incomplete / Verified / Denied". The two kinds of status are shown under different headings and never side by side, and the JSON fields have different names (`request_status` and `verification_status`). Only labels change. No stored data changes.

## 4. Backend endpoints

Public endpoints. All are POST, so the OSCA ID and birth date stay out of URLs and logs:
- `POST /api/v1/public/proxy-requests`: submit
- `POST /api/v1/public/proxy-requests/status`: latest request and its timeline
- `POST /api/v1/public/proxy-requests/resubmit`: only allowed when the status is `INCOMPLETE`

All three use a shared `verifySenior()` taken out of `Lookup`, so they get the same lockout, wrong-attempt count and "not found" wording. I'll add a limit **per OSCA ID** of 3 submissions or resubmissions per day, stored in `rate_limit_events`. I won't add a per-IP limit, following your earlier decision.

The lookup response gains `proxy: {reference_no, status, rep_name, relationship, staff_note, updated_at} | null`.

Staff endpoints (`staffOnly`, audit-logged):
- `GET /api/v1/proxy-requests?status=&barangay=&condition=&home_visit=&from=&to=&q=&page=` plus counts
- `GET /api/v1/proxy-requests/{id}`: details, automatic checks and timeline
- `POST /api/v1/proxy-requests/{id}/decision` with `{decision, note}`. A note is required for INCOMPLETE and DENIED.

Rules, in a new file `proxy/rules.go` with pure functions that can be unit tested:
- 1 representative per senior. A submission is refused if the senior already has an active representative or an open request.
- A representative may cover at most 2 seniors. `Verified` is blocked at 2.
- Relationship degree: `SECOND_DEGREE`, or `FLAGGED` (needs a caretaker certificate, and staff decide).
- Record must be active: not deceased, archived or transferred.
- Possible duplicate: same `rep_key`, or same mobile number, on another open request.

Bell: a new kind, `PROXY_REQUEST`, built from `FOR_REVIEW` requests, with the title "New representative request" or "Resubmitted request".

Audit actions: `PROXY_REQUEST_SUBMIT`, `PROXY_REQUEST_RESUBMIT`, `PROXY_REQUEST_DECIDE`, `PROXY_REQUEST_VIEW`.

Walk-in (`Register`): set `source = WALK_IN` and apply the same rules. A walk-in is refused if the senior has an open app request, and the error carries the request ID so the form can link to it.

Tests: unit tests for the rules, the reference format, status changes, rep_key and the bell kind; one integration test in the style of `proxy_integration_test.go`.

## 5. Dashboard (phase 3)

- Route `/proxy-requests` and a **"Proxy Requests"** sidebar entry with a count badge (For review).
- `pages/proxy_requests_page.dart`: tabs, filters, and an App / Walk-in source chip.
- `widgets/proxy_request_panel.dart`: the senior's details, the request, the automatic checks (green, amber or red), the timeline, and three decision buttons. `Verified` is disabled while a blocking check fails.
- `widgets/proxy_panel.dart` (walk-in form): new relationship list with an amber notice, a notice and link when there is a pending request, a "SPA instead" switch on the letter, a new "Photo with senior" toggle, a source chip on rows, and the new status labels.
- Overview card on `dashboard_page.dart`, plus `providers.dart`, `psbc_api` API methods and models.

## 6. Mobile app (phase 4)

New files under `frontend/apps/mobile/lib/proxy/`:
- `proxy_card.dart`
- `proxy_intro_screen.dart`
- `proxy_form_screen.dart` (3 steps)
- `proxy_success_screen.dart`
- `proxy_status_screen.dart`
- `proxy_watch.dart` (fingerprints, the same pattern as `payout_watch.dart`)
- `notices_screen.dart`

`result_screen.dart` shows the card and a change banner. The OSCA ID and birth date stay in memory for the session only and are never saved.

The notices list stores only `{kind, status code, reference no, time}` under a fingerprinted key. It stores no names.

Every new string gets EN, FIL and CEB text in `translations.dart`. Body text will be at least 18 sp and tap targets at least 56 dp.

## 7. Push notifications (your question)

I don't recommend adding Firebase now:
- There are no accounts, so a device token would have to be linked to a senior with nothing but an OSCA ID and birth date. Several seniors often share one phone.
- It brings in Google Play services and Firebase setup, plus new privacy text to write.
- Seniors open the app rarely, so a push would usually come too late to matter anyway.

A better later step would be an **SMS to the representative's mobile number** on each decision. You would collect that number anyway, and SMS reaches basic phones. It costs money per message through an SMS gateway. I won't add it unless you ask.

## 8. Risks

- **Changing `MaxPerBeneficiary` from 3 to 1** affects seniors who already have 2 or 3 representatives (see Q1).
- The **lookup privacy promise changes**: the representative's name would be shown to anyone who knows the OSCA ID and birth date (see Q4).
- `rep_key` is a weak match. One spelling change in a name gives a different key (see Q2).
- `representatives_by_rep_key` must be **backfilled** from existing representatives. The backfill only adds new index rows and changes no existing data (see Q3).
- The backup and restore table list must include the new tables.

## 9. Questions before Phase 2

1. **Seniors who already have more than 1 representative.** I recommend keeping them as they are and showing an "Over the limit" warning on those registry rows. New registrations for those seniors would be blocked until staff revoke the extras by hand. Nothing would be revoked automatically. Do you agree?
2. **Representative matching key.** My suggestion is the normalized name, ID type and last 4. I'd also add a **keyed hash (HMAC) of the full ID number**, which matches the person exactly without storing the ID. Is the hash acceptable? Or should we keep "last 4 only" strictly?
3. **Backfill** `representatives_by_rep_key` from existing representatives, using a one-time command similar to `cmd/devseed`. Is that OK?
4. **Showing the representative's name and relationship** in the senior app, after OSCA ID and birth date. Is that OK?
5. **Legacy `IN_LAW` value.** New forms would offer `PARENT`, `PARENT_IN_LAW` and `CHILD_IN_LAW`. Old `IN_LAW` rows would show as "In-law (unspecified)" with an amber flag. Is that OK?
6. **When a request is Verified,** should the registry row be created automatically (my recommendation), or should staff press a button?
7. **After a denial,** may the senior send a new online request later, or only through a walk-in?
