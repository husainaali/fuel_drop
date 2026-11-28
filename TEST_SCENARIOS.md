# Fuel Drop — manual test scenarios

Everything you need to run the full request → manage → serve cycle by yourself: setup, accounts, passwords, and step-by-step scenarios with expected results.

Roles and where each one lives:

| Role | Does | Where |
|---|---|---|
| **Admin** | Creates / edits / disables driver and office accounts | Admin portal (`admin/index.html`, port 5050) |
| **Customer** | Registers, adds sites + assets, **requests** fuel, tracks, signs receipt | Flutter app, mobile layout |
| **Office** | **Manages** orders: assign, auto-assign, reassign, invoices, ledger, team | Flutter app, web dashboard (window ≥ 900 px wide) |
| **Driver** | **Serves**: duty, load tanker, drive, dispense, sign-off, tank dip | Flutter app, mobile layout (narrow the window or use Chrome DevTools device mode) |

Order status flow: `placed → approved → assigned → loaded → en_route → dispensing → signed → invoiced`.

---

## 1. Setup (once)

### 1.1 Create the QA accounts and data

```bash
node tool/seed_qa.mjs            # create / refresh accounts + baseline data (safe to re-run)
node tool/seed_qa.mjs --reset    # same, but first wipes QA orders, events and today's QA ledger
```

It uses your Firebase CLI login and the live project (`fuel-drop-bh`). Everything it creates is prefixed `qa_`, `tq` or phone `3900 0xxx`, so it never touches your real data or the existing `demo_*` seed. Run `--reset` between full runs to get back to the baseline in section 3.

Optional: `node tool/seed.mjs` adds the older demo orders/tankers (not needed for these scenarios).

### 1.2 Run the apps

Firebase Auth keeps one signed-in user per browser origin, so give each role its own **port** (or its own Chrome profile) and you can have all roles open at once.

```bash
# Admin portal
python3 -m http.server 5050 -d admin            # → http://localhost:5050

# Flutter app: build once, serve the same build on one port per role
flutter build web
python3 -m http.server 8081 -d build/web &      # customer  → http://localhost:8081
python3 -m http.server 8082 -d build/web &      # driver    → http://localhost:8082
python3 -m http.server 8083 -d build/web &      # office    → http://localhost:8083
```

(For quick single-role work, `flutter run -d chrome` also works. After code changes re-run `flutter build web`.)

Window sizing: office at full width (≥ 900 px = dashboard layout). Customer and driver in a phone-sized window (about 400 × 800) — Chrome DevTools → device toolbar is easiest.

Browser permissions: allow **location** when asked (site pinning, driver tracking). NFC and the camera are not available on desktop web — see "Web limitations" at the end.

---

## 2. Accounts and passwords

Sign in with the 8-digit number (the app adds `+973`) and the password.

| Role | Name | Mobile (8 digits) | Password | Notes |
|---|---|---|---|---|
| Admin | QA Admin | `3900 0001` | `FdAdmin#01` | Office role + admin. Works on the admin portal **and** the app |
| Office | QA Office Sara | `3900 0002` | `FdOffice#02` | Main office user |
| Office | QA Office Khalid | `3900 0003` | `FdOffice#03` | Second office user (concurrent edits) |
| Driver | QA Driver Dana | `3900 0011` | `FdDriver#11` | Tanker **QA-01** (empty, off duty) |
| Driver | QA Driver Ali | `3900 0012` | `FdDriver#12` | Tanker **QA-02** (on duty, only 150 L diesel) |
| Driver | QA Driver Nawaf | `3900 0013` | `FdDriver#13` | **No tanker** (admin assigns one in A8) |
| Driver | QA Driver Temp | `3900 0014` | `FdDriver#14` | Throw-away, for the disable/enable test |
| Customer | QA Marine Co | `3900 0101` | `FdCust#101` | Company, 3 assets, 1 site |
| Customer | QA Omar | `3900 0102` | `FdCust#102` | Individual, **no** sites/assets |
| Customer | QA Farm Co | `3900 0103` | `FdCust#103` | Company, 2 assets, 1 site |
| — | *(do not create)* | `3900 0199` | `FdCust#199` | Reserved for the self-registration scenario B2 |
| — | *(do not create)* | `3900 0015` | `FdDriver#15` | Reserved for the "create driver" scenario A4 |

Sign out: customer → bell/**Account** icon → *Sign out*; office → *Sign out* in the sidebar; driver → **long-press** the duty pill at the top (or *Sign out* on the "no tanker" screen); admin → *Sign out* in the header.

---

## 3. Baseline data (after `seed_qa.mjs`)

**Prices (BD/L):** Jayyid 0.140 · Mumtaz 0.200 · Super 0.235 · Diesel 0.180

**Tankers**

| Code | Driver | Compartments | On duty | In tank |
|---|---|---|---|---|
| QA-01 | Dana | C1 Diesel 9000 L · C2 Mumtaz 4000 L | No | 0 / 0 |
| QA-02 | Ali | C1 Diesel 6000 L | **Yes** | 150 L diesel |
| QA-03 | — (none) | C1 Diesel 3000 L | No | 0 |

**Customers**

| Customer | Site | Asset | Fuel | Cap. | Level | Top-up to full |
|---|---|---|---|---|---|---|
| QA Marine Co | QA Marina, Pier 2 | Pearl (boat) | Mumtaz | 300 L | 40 % | **180 L** |
| | | Dana (boat) | Mumtaz | 300 L | 40 % | **180 L** |
| | | Dock generator | Diesel | 500 L | 25 % | **375 L** |
| QA Farm Co | QA Farm, pump house | Water pumps | Diesel | 600 L | 10 % | **540 L** |
| | | Farm generator | Diesel | 500 L | 90 % | **50 L** |
| QA Omar | *none* | *none* | | | | |

---

## 4. Scenarios

Conventions: **Expected** lines are what you should see. If something differs, that is a finding. Tick the boxes as you go. Where a scenario needs another role to act, it says so.

### A. Admin portal (`http://localhost:5050`)

- [ ] **A1 · Non-admin is rejected.** Sign in with `3900 0002` / `FdOffice#02` (office, not admin). *Expected:* "This account is not an admin." and you stay on the login form. Repeat with a customer (`3900 0101`).
- [ ] **A2 · Wrong password / bad number.** `3900 0001` + wrong password → "Wrong phone number or password". A 7-digit number → "Enter an 8-digit Bahrain number".
- [ ] **A3 · Admin sign-in.** `3900 0001` / `FdAdmin#01`. *Expected:* dashboard with the create form on the left, staff list on the right showing all QA office + driver accounts; header shows "QA Admin · +97339000001".
- [ ] **A4 · Create a driver.** Role **Driver**, name `QA Driver New`, mobile `3900 0015`, click **Generate** (or type `FdDriver#15`), tanker **QA-03**. *Expected:* green "Created. Share these sign-in details…" with `+97339000015 · <password>`; the form resets; the new row appears in the list with tanker `QA-03`; the QA-03 dropdown label now shows "— QA Driver New". Then sign into the app (port 8082) with the new credentials → driver home for QA-03.
- [ ] **A5 · Create an office user.** Role **Office**, name `QA Office New`, mobile `3900 0004`, password `FdOffice#04`. *Expected:* created; no tanker box shown; row has an OFFICE pill. Sign in on the app (port 8083) → dispatch board.
- [ ] **A6 · Validation + duplicates.** Empty name → "Enter a name". Password `abc` → "Password must be at least 6 characters". Number `3900 0011` again → "This mobile number already has an account".
- [ ] **A7 · Search and filter.** Type `dana` in search → only Dana. Segment **Driver** / **Office** / **All** filters the list.
- [ ] **A8 · Edit / reassign a tanker.** Edit **QA Driver Nawaf** → rename to `QA Driver Nawaf K` and pick a tanker that has no driver. QA-03 is free only if you skipped A4; otherwise first add a spare tanker (scenario E9, e.g. QA-04) and pick that. *Expected:* list shows new name + tanker code; tanker label shows the driver name; Nawaf now sees a route screen instead of "No tanker assigned".
- [ ] **A9 · Disable / enable.** Disable **QA Driver Temp** (`3900 0014`). *Expected:* row greyed with DISABLED pill; no tanker driver name. On port 8082 sign in as Temp → "This account has been disabled. Contact the office." Click **Enable** → sign-in works again (then "No tanker assigned…" screen).
- [ ] **A10 · Can't disable yourself.** Your own row has **Edit** but no Disable button.
- [ ] **A11 · Audit trail.** In the Firebase console under `events` there are entries "Created driver account · QA Driver New" and "Disabled/Enabled driver account · QA Driver Temp" (actor *Admin*).

### B. Onboarding and sign-in (app)

Use the customer port (8081) unless noted.

- [ ] **B1 · Welcome screen.** Shows Fuel Drop, fuel types, the two choices (sign in / create account) and the line "Drivers and office staff: your account is set up by the office."
- [ ] **B2 · Register a company.** Create account → **Company** → name `QA Fresh Co`, CR `CR 900199-1`, mobile `3900 0199`, password `FdCust#199`, confirm. *Expected:* lands on the customer home with an empty state ("Add the vehicles, boats, generators and tanks…" / **Add your first asset**). In Firebase: `users/<uid>` role `customer`, a new `companies/…`.
- [ ] **B3 · Register an individual.** Same, **Individual** (no CR field), mobile `3900 0198`, password `FdCust#198`. *Expected:* same, label says "Full name".
- [ ] **B4 · Registration validation.** 7-digit mobile → "Enter your 8-digit Bahrain mobile number"; password < 6 chars → error; mismatched confirm → error; existing number (`3900 0101`) → "This number already has an account. Sign in instead."
- [ ] **B5 · Sign-in errors.** Wrong password → "Wrong phone number or password". Empty password → "Enter your password".
- [ ] **B6 · Role routing.** Sign in as customer `3900 0101` → `/c` home. As driver `3900 0011` → driver route screen. As office `3900 0002` → dispatch board. Each lands on its own home.
- [ ] **B7 · Role guard.** A signed-in user only ever sees their own role's screens: there is no way to reach the office board from the customer session. Sign out → returns to the welcome screen, and a signed-out user cannot open any role screen.
- [ ] **B8 · Session persistence.** Sign in, hit browser refresh → still signed in on the same home.
- [ ] **B9 · Disabled user mid-session.** (Needs A9 done.) Disable a driver while they are signed in, then refresh their tab → signed out with no access.

### C. Customer — sites and assets

- [ ] **C1 · First asset with a new site.** Sign in as **QA Omar** (`3900 0102`) → **Add your first asset** → kind *Generator*, name `Omar Gen`, fuel Diesel, capacity `200`, level `30` → **+ New site at my location** → name `Omar Villa`, access `06:00–22:00`, **Pin by GPS** (allow location) → **Save asset**. *Expected:* returns to assets; asset shows 30 %; home shows "Running low" with it.
- [ ] **C2 · Site without GPS.** Repeat adding a second asset, **block** location in the browser. *Expected:* toast "Location unavailable — site saved without a GPS pin".
- [ ] **C3 · Asset validation.** Save with empty name, capacity `0`, or level `150` → toast "Enter a name, tank capacity and a level between 0 and 100%". Save with no site chosen → "Choose where the asset is".
- [ ] **C4 · Assets list.** As **QA Marine Co**: Assets screen lists Pearl, Dana, Dock generator sorted by lowest level first (Dock generator 25 % first). Home "FLEET FUEL STATUS" matches.
- [ ] **C5 · NFC pairing.** On web, tapping the NFC row shows "NFC is not available on this device. Pair the tag from the phone app." (Real pairing needs a phone.)

### D. Customer — request fuel (**request**)

Sign in as **QA Marine Co** (`3900 0101`) unless noted.

- [ ] **D1 · Call a tanker now.** Home → **Call a tanker**. *Expected:* assets below 50 % are pre-selected (all three); site shows "QA Marina, Pier 2 · pay on company credit"; total = 180 + 180 + 375 = **735 L**; estimate = 360 × 0.200 + 375 × 0.180 = **BD 139.500**; a "+ CALL-OUT FEE" tag and a nearest-tanker/ETA hint appear. Tap **Call tanker now**. *Expected:* lands on tracking screen; code `FD-2xxxx`; status *placed* ("Order … sent to the office"). Note the code → **order D1**.
- [ ] **D2 · Fixed amount on one asset.** New order → deselect all but *Pearl* → tap its litres → **Set amount** `100` → total 100 L, row says "fixed amount"; **Fill to full** resets to 180. Submit as a call. → **order D2**.
- [ ] **D3 · Schedule once.** Home → **Schedule** → pick a day (≥ tomorrow), a slot (06–08 / 08–12 / 12–16), repeat *Just once*, select *Dock generator* → **Confirm scheduled delivery**. *Expected:* tracking screen; appears in **Schedules** under UPCOMING. → **order D3**.
- [ ] **D4 · Recurring weekly.** Schedule → repeat **Every week** → *Pearl* + *Dana* → confirm. *Expected:* Schedules screen lists it under RECURRING PLANS as "Every <weekday>". → **order D4** (becomes a new order after sign-off, see G3).
- [ ] **D5 · Recurring monthly.** Same with **Every month** (use *Dock generator*). → **order D5**.
- [ ] **D6 · Empty-asset customer.** As **QA Fresh Co** from B2 (no assets) → Call a tanker → "Add an asset first so we know what to fill." with **Add asset**.
- [ ] **D7 · Data isolation.** As **QA Farm Co** (`3900 0103`): home shows only Farm orders/assets — none of the Marine orders above. Place **order F1**: Call → *Water pumps* (540 L) + *Farm generator* (50 L) → 590 L, all diesel → submit.
- [ ] **D8 · Order lifecycle visible to the customer.** Keep the customer's tracking screen open while office/driver scenarios run: banner text changes *placed → approved → Tanker QA-01 assigned → on the way → dispensing*, driver name/plate/fuel on board appear, **Call driver** / **Message driver** buttons present, ETA and ARRIVING chips on the map.

### E. Office — manage (**manage**), on port 8083, wide window

- [ ] **E1 · Dispatch board.** Sign in as `3900 0002`. *Expected:* KPIs — Open orders, Tankers on duty (`1 / 3` — only QA-02 is on duty), Dispensed today, Needs attention. Columns: New requests · Assigned · En route / on site · Delivered today. Orders D1–D5 and F1 are under **New requests** (calls first, then scheduled; calls marked high priority). Live tankers panel lists QA-01/02/03 plus any others.
- [ ] **E2 · Order for a customer (call).** **+ Order for a customer** → customer `QA Omar` → **Call now** → select `Omar Gen` → **Place call order**. *Expected:* new order in New requests, shown as placed by Office. → **order E2**.
- [ ] **E3 · Order for a customer (schedule).** Same dialog → **Schedule** → pick date/time → place. → shows `SCHED · <time>`.
- [ ] **E4 · Auto-assign when nothing fits.** Click **Auto-assign** now (only QA-02 on duty with 150 L). *Expected:* toast "No on-duty tanker has enough fuel for the new orders". Nothing moves. (This is the insufficient-stock check.)
- [ ] **E5 · Manual assign.** Open order **D1** → **Assign →** → "Pick a tanker" list (sorted by ETA, shows on-duty state / fuel) → choose **QA-01** → **Assign & send**. *Expected:* order moves to **Assigned**; assign panel shows "QA-01 · QA Driver Dana"; customer's tracking says "Tanker QA-01 assigned"; the order's log shows "Approved · priority high" and "Assigned to QA-01 · driver QA Driver Dana". Assign **D2** and **E2** to QA-01 too (they will be stops 2 and 3; calls are inserted ahead of scheduled stops).
- [ ] **E6 · Assign a scheduled order.** Assign **D3** to QA-01 → it is added after the call orders (appended, not pushed to the front).
- [ ] **E7 · Reassign.** Open the assigned order **D2** → **Reassign** → pick **QA-03** → assign. *Expected:* order now shows QA-03 (no driver name yet); move it back to QA-01 afterwards.
- [ ] **E8 · Contact actions.** On an assigned order: **Call driver** (opens `tel:` link), **Meter photos** (empty until delivery). On the order panel the status/priority mini-cards show correct values.
- [ ] **E9 · Team → add tanker.** Sidebar **Team** → **Add tanker** → code `QA-04`, plate `90004`, C1 Diesel 2000 → **+ Compartment** (Mumtaz 1000) → **Save**. *Expected:* appears in the tanker list. The Team screen also lists staff (read-only; says "Staff accounts are created by an admin on the admin page").
- [ ] **E10 · Customers screen.** Sidebar **Customers** → lists QA Marine Co / QA Omar / QA Farm Co (and any you registered) with kind, CR and their assets with levels.
- [ ] **E11 · Late flagging.** (Time-dependent.) An unassigned call order older than 60 min, or a scheduled order 2 h past its slot, shows `late 1h` in red and raises **Needs attention**. Leave D-orders unassigned for > 1 h, or schedule an earlier slot today (06–08) and check after 10:00.
- [ ] **E12 · Concurrency.** Sign in `3900 0003` (second office) in another profile. Assign the same unassigned order from both. *Expected:* the last write wins; both boards stay consistent via live updates; no crash.
- [ ] **E13 · Sidebar "SOON" items.** Schedules / Invoices / Messages are placeholders — not part of this test.

### F. Driver — serve (**serve**), on port 8082, phone-size window

Prerequisite: office scenarios E5–E6 done so **QA-01 has stops**.

- [ ] **F1 · Driver with no tanker.** Sign in `3900 0013` (Nawaf) **before** A8. *Expected:* "No tanker assigned to QA Driver Nawaf yet. Ask the office." + **Sign out**.
- [ ] **F2 · Route screen.** Sign in `3900 0011` (Dana). *Expected:* header `QA-01 · <date>`, **Off duty** pill, TANKER LOAD card "Not loaded today" with `C1 Diesel 0 / 9,000 L`, `C2 Mumtaz 0 / 4,000 L`; stop list shows D1, D2, E2 (ASAP) then D3.
- [ ] **F3 · Go on duty.** Tap the duty pill → **On duty** (teal). *Expected:* office board shows Tankers on duty `2 / 3`; log entry "On duty". Browser asks for location — allow; QA-01's map position now updates.
- [ ] **F4 · Record loading.** **Record loading** → C1 Diesel `3000`, C2 Mumtaz `1000` → **Save load**. *Expected:* card shows "Loaded HH:MM · depot", fill levels update; assigned orders move to status **loaded**; office Ledger shows QA-01 with loaded **4,000 L**. Orders assigned to QA-01 *after* this point jump straight to **loaded**.
- [ ] **F5 · Auto-assign now succeeds.** In office click **Auto-assign**. Rule: each unassigned order goes to the on-duty tanker that holds at least the order's total litres of the order's *first line's* fuel, choosing the one with the fewest open stops → toast "Assigned n order(s)". Orders that no on-duty tanker can cover (e.g. Farm **F1**, 590 L diesel, vs QA-01's 3,000 L ok, QA-02's 150 L not) stay in New requests. Try it once with a small order (like D2, 100 L) and once with an oversized one.
- [ ] **F6 · Start the stop.** Button **Start stop 1 · QA Marine Co** → order becomes **en_route** ("On the way to QA Marine Co"). *Expected:* customer tracking changes to "Tanker QA-01 is on the way", ETA chip updates; office column "En route / on site".
- [ ] **F7 · Stop screen.** *Expected:* `STOP 1 OF 4 · FD-…`, **Navigate** (disabled if the site has no GPS) and **Customer** call buttons, safety checklist 0/5: engine off · earth cable · fire extinguisher · no-smoking · spill kit. The start button reads "Complete safety check to start" until all 5 are ticked, then "**Arrived · start dispensing**". Tap → order **dispensing**; customer sees "Tanker QA-01 is dispensing".
- [ ] **F8 · Dispense, NFC manual.** For the first asset: tap the NFC verify action → on web "NFC is not available" → **"It's the right tank"**. *Expected:* line marked verified (manual); office order log shows "Tag … NOT scanned · confirmed manually".
- [ ] **F9 · Meter validation.** Meter start `1000`, end `1000` (or empty / end < start) → **Photo meter & next** → toast "Enter the meter start and end readings". Then start `1000`, end `1180` (180 L).
- [ ] **F10 · Photo step.** On web the camera may not open → toast "No meter photo — the office will see this line without proof". Delivery line is still saved (note this when reviewing proof in the office **Meter photos** dialog). With a real phone camera the photo is stored.
- [ ] **F11 · Multi-asset order.** For D1 (three assets) the header reads "ASSET 1 OF 3 …"; repeat verify → meters for each asset; the fuel on-board/remaining indicator for the compartment decreases. After the last asset you land on **Hand over to customer**.
- [ ] **F12 · Handover validation.** Confirm with empty "Received by" or empty signature → toast "Enter who received the fuel and get their signature".
- [ ] **F13 · Handover success.** Received by `Captain Ahmed — Manager`, draw a signature → **Confirm & close stop 1**. *Expected:* back on the route; stop 1 shows "Delivered · … signed"; "1 STOPS DONE"; next stop button reads "Start stop 2 …". Sync badge says "Office synced" (or "Offline · will sync" if offline).
- [ ] **F14 · Offline sync.** (Optional) DevTools → Network → Offline, close a stop, go back online. *Expected:* the sign-off syncs automatically.
- [ ] **F15 · Finish all stops.** Repeat F6–F13 for the remaining stops. Button reads **No open stops** at the end.
- [ ] **F16 · Tank dip (variance).** **Tank dip** → enter litres left. Work out the expected figure from the office Ledger row (*loaded − dispensed*) and enter a value **15 L lower** (e.g. expected 2,165 → enter `2150`). *Expected in office Ledger:* variance `−15.0 L`, status **Check** (|variance| > 10) and a "Variance · QA-01 · QA Driver Dana" alert with *Call driver* / *Open log*. Re-dip with **2164** → "Within tolerance"/"Balanced".
- [ ] **F17 · Reload and off duty.** **Reload** updates the load figures; long-press the duty pill → signs out; tapping it toggles **Off duty** (log shows "Off duty").
- [ ] **F18 · Driver isolation.** Dana only sees QA-01's orders; sign in as Ali (`3900 0012`) and confirm his route is only QA-02's stops (empty until assigned).

### G. Closing the loop (customer / office)

- [ ] **G1 · Receipt.** Customer tracking for a delivered order shows **View delivery receipt**: total litres dispensed, per-asset meter start → end, SIGNED BY name, PROOF (photos if any), "Charged to company credit" with BD amount (litres × price).
- [ ] **G2 · Rating.** Tap ★ 1–5 → persists after refresh; "Rate <driver first name>'s delivery". **Invoice INV-…** button shows toast "…is with the office. PDF download comes with billing setup." **Done** returns home.
- [ ] **G3 · Recurring order re-booked.** After signing off the recurring orders (D4 weekly, D5 monthly), a **new placed order** is created automatically: scheduled +7 days (weekly) / +1 month (monthly), same slot/lines. Check Schedules (customer) and New requests (office). Log: "Next weekly visit booked · FD-…".
- [ ] **G4 · Asset levels.** After sign-off, the customer's asset levels rose by dispensed ÷ capacity (e.g. Pearl 40 % + 180/300 = 100 %); "Running low" list updates.
- [ ] **G5 · Invoice hold.** Office → open a delivered order → **Hold invoice** → status chip "Invoice held" (red outline); **Release invoice** reverses it. Logged as "Invoice held for review" / "released".
- [ ] **G6 · Transaction log.** Office Reconciliation → **Change order ▾** → pick a delivered order: log shows, in order, Customer placed → Office approved/assigned → Driver loaded / on the way / tag verified / litres dispensed → Customer signed → System invoice drafted.
- [ ] **G7 · Close shift.** Reconciliation → **Close shift & export** → toast "Shift <day> closed · CSV copied to clipboard". Paste the CSV: columns `tanker, loaded_l, dispensed_l, in_tank_l, variance_l, stops, stops_done`.
- [ ] **G8 · Dashboard KPIs.** "Dispensed today" and "n deliveries signed" match the sum of signed orders; "Delivered today" column lists them with invoice numbers.

### H. End-to-end golden path (≈ 15 min, all roles, runs the whole product once)

1. Admin (5050): create driver `3900 0015` / `FdDriver#15` → tanker **QA-03** (A4). Optional here; the golden path itself uses Dana on QA-01.
2. Driver Dana (8082): sign in → **On duty** → **Record loading** C1 `3000`, C2 `1000`.
3. Customer Marine (8081): **Call a tanker** for Pearl + Dana + Dock generator → note code.
4. Office Sara (8083): the order appears in New requests (high priority) → open it → **Assign →** **QA-01** → **Assign & send** (manual assign, because the order mixes Mumtaz and diesel) → customer sees "Tanker QA-01 assigned" and the order shows *loaded*.
5. Driver: **Start stop** → tick 5 safety checks → **Arrived · start dispensing** → verify manually → meters 1000→1180, next asset 2000→2180, generator 500→875 → photo/no photo → handover: `Captain Ahmed`, signature → **Confirm & close**.
6. Customer: tracking shows each state change live → **View delivery receipt** → rate ★★★★★.
7. Driver: **Tank dip** with litres left that are 15 L short → Office **Reconciliation** shows variance **Check** → **Close shift & export**.
8. Admin: disable `3900 0015`; driver cannot sign back in.

### I. Negative and security checks

- [ ] **I1 ·** A customer cannot see another customer's orders (compare Marine vs Farm home screens).
- [ ] **I2 ·** A customer cannot create a staff account by registering: registering with a staff number (`3900 0011`) → "This number already has an account."
- [ ] **I3 ·** A customer cannot self-assign a role: new registrations are always `customer` (check `users/<uid>/role` in the Firebase console).
- [ ] **I4 ·** A driver cannot assign orders or edit tankers they don't drive (no UI; try via console only if you want to verify the rules).
- [ ] **I5 ·** A disabled office user loses access to customers/orders data (disable `3900 0003`; their board no longer loads / they are signed out).
- [ ] **I6 ·** Too many wrong passwords on one number → "Too many attempts. Try again in a few minutes."
- [ ] **I7 ·** With the network off, sign-in shows "No connection. Check your internet and try again."

---

## 5. Where to verify data (Firebase console → Realtime Database)

| Path | What to check |
|---|---|
| `users/{uid}` | `role`, `phone`, `name`, `tankerId` (driver) / `companyId` (customer), `disabled` |
| `admins/{uid}` | `true` only for QA Admin (and your real admin) |
| `orders/{id}` | `status`, `times/*` timestamps, `tankerId`, `stopOrder`, `dispensedL`, `invoiceNo`, `rating`, `invoiceHold` |
| `deliveries/{id}` | per asset `meterStart/End`, `nfcManual`, `photo`; `receivedBy`, `signature`, `signedAt` |
| `shiftLedger/{yyyy-MM-dd}/{tanker}` | `loadedL`, `dispensedL`, `inTankL`, `stops`, `stopsDone`, `closed` |
| `tankers/{id}` | `onDuty`, `state`, compartments `currentL`, `lat/lng`, driver name/phone |
| `events` | append-only audit trail for every action above |

---

## 6. Reset and clean-up

```bash
node tool/seed_qa.mjs --reset    # back to the section 3 baseline (orders, events, today's ledger, sites/assets)
```

Accounts you create by hand (QA Driver New, QA Office New, registered QA Fresh Co / individuals) are not touched by `--reset`; disable them on the admin portal or delete them in Firebase console → Authentication + Realtime Database (`users/{uid}`, `companies/{cid}`). To retire everything QA, delete the users with phones `+9733900xxxx` and records prefixed `qa_`/`tq`.

## 7. Known limits while testing on web

- **NFC** is not available on desktop web: the driver always uses "It's the right tank" (manual confirmation, flagged to the office). Real tag pairing/scanning needs the phone app.
- **Camera** for meter photos usually isn't available on desktop; the flow continues with "No meter photo" (flagged).
- **Location** needs the browser permission; without it, sites have no GPS pin and the driver's Navigate button is disabled.
- Office sidebar items **Schedules / Invoices / Messages** are marked SOON; invoice PDF download is a placeholder toast.
- **Late** alerts (E11) and some totals depend on the real clock.
- Customer **Smart refill (auto)** is a placeholder (needs level sensors).
