# Manual tests on the live site after the 3NF change (schema v7)

**Site:** <https://students.cs.ucy.ac.cy/~ichara09/mdms/>. It uses the database `ichara09` on SQL2025, which holds
fresh `import.sql` demo data. VPN on.
**Connect page:** database `ichara09`, login `ichara09`, your SQL password.
**Demo password:** every demo account uses `Passw0rd!23`.

How to use this list:

* Each row says what to do and what you should see. Tick it when it matches.
* ★ marks the steps that use the new 3NF tables. Look at those most carefully.
* **Time:** every page should appear in under 2 s. Note any that feels slow. The automatic run measures every page
  and every procedure anyway.
* **Order matters.** The steps follow the demo data, and later steps use what earlier ones created. For example,
  the request of C5 is the job of E1, which the technician does in F2.
* **Dates.** The demo data was imported on 30/11, so its readings are on **30 and 31 October 2026**. Today that is
  an *earlier* month, so a consumer sees it only after buying past data. consumer2 has bought October for meter 3;
  consumer1 has not, until C8.
* These steps **write to the demo database**. When you finish, tell me and I will rebuild `ichara09` with
  `build_all.sql`, so the demo data is clean again. I will ask before doing it.

Wrong results to look for:

* "Service problem" or an HTTP 500;
* an empty district, municipality or parish where one existed before;
* a missing severity badge;
* an address under a job that is not that job's premise.

---

## A. Connect, login, access control (anyone)

| ✓ | ID | Steps | Expected |
|---|---|---|---|
| ☐ | A1 | Open the site and type a **wrong** SQL password on the Connect page. | "Login failed: check the login name and the password."; you stay on Connect. |
| ☐ | A2 | Connect correctly, then log in as `consumer1@example.cy`. | Consumer menu: My premises, Readings, Totals, Past data, Events and alerts, Requests, Bills and payments, Privacy (GDPR), My profile. |
| ☐ | A3 | While logged in as consumer1, change the address to `…/mdms/tso/`. | 403 Access denied. |
| ☐ | A4 | Log out, then log in as `tso@mdms.cy`. | No second Connect page; TSO menu only. |
| ☐ | A5 | Log out; on the login page press **Disconnect**. | Back to the Connect page. |
| ☐ | A6 | Throughout the tests, watch the address bar. | It always stays under `/~ichara09/mdms/`. |

## B. Accounts

| ✓ | ID | Steps | Expected |
|---|---|---|---|
| ☐ | B1 | Login page → create a **consumer** account with a Greek name (e.g. *Μαρία Τεστ*, `maria.test@example.cy`). Log in with it. | Works at once; the Greek name is shown correctly. Keep this account for C1–C3. |
| ☐ | B2 | Log out → **Register as a technician** (with a small JPG photo). | The account is PENDING; you are asked for documents; there are no jobs. |
| ☐ | B3 | As the new consumer of B1: My profile → change the phone → save. Then **Change my password**, log out, and log in with the new password. | Saved; the old password is refused, the new one works. (Do this on the B1 account, not on a demo account.) |

## C. Consumer

| ✓ | ID | Account | Steps | Expected |
|---|---|---|---|---|
| ☐ | C1 ★ | B1 account | My premises → add a premise: district **Λευκωσία**, municipality **Λευκωσία**, parish **Δοκιμή**, postal code **1099**, any address and coordinates (35.17, 33.36). | The premise is added and listed with *Δοκιμή, Λευκωσία, Λευκωσία 1099*. |
| ☐ | C2 ★ | B1 account | Add a second premise with postal code **2018**, parish **Άλλη ενορία**, district Λευκωσία, municipality Στρόβολος. | **Refused** with *"Invalid input: postal code 2018 is Άγιος Δημήτριος, Στρόβολος, Λευκωσία."* No premise is added. This is the new 3NF rule: one postal code means one area. |
| ☐ | C3 ★ | B1 account | Add a premise with postal code **2018**, parish **Άγιος Δημήτριος**, municipality **Στρόβολος**, district **Λευκωσία**. | Accepted: the same area as the existing postal code. |
| ☐ | C4 | consumer1 | My premises; Readings for premise 1, 30–31/10/2026. | Greek addresses with parish, municipality, district and postal code. The readings are **refused** with "not bought for this period" and a link to buy (by design, until C8). |
| ☐ | C5 | consumer2 | Readings and Totals (daily, monthly) for **premise 3**, 30–31/10/2026. | 15-minute rows with import and export; daily totals for 30 and 31/10; an October total. |
| ☐ | C6 ★ | consumer2 | Events and alerts for premise 3. | The voltage event (198.5 V, `VOLTAGE_SAG`) with a **WARNING** badge. |
| ☐ | C7 ★ | consumer2 | Past data. | Meter 3 shows the access bought for the previous month (meter number and the dates from–to). The readings of that month open. |
| ☐ | C8 ★ | consumer1 | Past data: quote and buy **October 2026** (01/10–31/10) for premise 1's meter. Then repeat C4. | The payment is accepted; the purchase is listed with meter and dates; premise 1's readings of 30–31/10 now open. |
| ☐ | C9 | consumer1 | Requests: submit a **TECHNICAL_CHECK** for premise 1 ("tests v7"). | Listed as SUBMITTED, **with the premise address**, with the METER_CHECK fee. Open its History: one entry. Keep it for E1. |
| ☐ | C10 ★ | consumer1 | Bills and payments: pay **1.00** of an open bill. | `paid` and `remaining` change. The payment appears in the payments list (the bill payment has no meter or dates; the C8 purchase has them). |
| ☐ | C11 ★ | consumer1 | Privacy (GDPR): submit a **retention reduction** for premise 1's meter. | Listed as SUBMITTED. Keep it for E4. |
| ☐ | C12 | consumer1 | Events and alerts: set the monthly threshold of premise 2 to 10 kWh. | Saved. (The alert itself comes from the officers' job; not needed here.) |

## D. DSO (`dso@mdms.cy`)

| ✓ | ID | Steps | Expected |
|---|---|---|---|
| ☐ | D1 ★ | **Events** → raise a **tamper alert** for network id `NET-0004`. | The event is listed with a **CRITICAL** badge. A new ANTI_TAMPER work order is created (TR20); see E2. |
| ☐ | D2 ★ | Events: filter by severity **CRITICAL**, then **WARNING**, then by type `VOLTAGE_SAG`. | Each filter shows only the matching events, and each badge matches. |
| ☐ | D3 | **Ingest packets**: paste one packet for `NET-0001` for a time of today (the format of the page's example). | MATCHED, readings inserted. |
| ☐ | D4 | **Run VEE** for the day of D3, then **Suspect readings**, then **Finalize a day** for that day. | VEE runs; any suspects are listed; finalize reports the result per meter, with no error. |
| ☐ | D5 | **Network reports**: voltage, phase unbalance, and technical losses for a **level-1** transformer. | Rows, no error. |
| ☐ | D6 | Transformer tree, Current state, Map. | They open; the map shows rectangles and meters. |

## E. Officers (`officer1@mdms.cy`, `officer2@mdms.cy`)

| ✓ | ID | Account | Steps | Expected |
|---|---|---|---|---|
| ☐ | E1 ★ | officer1 | **Work orders** → open consumer1's TECHNICAL_CHECK (C9) → **Assign** it to tech1 tomorrow, 10:00–11:00. | Premise address and district **Λευκωσία** shown (the job now stores only the meter). The available-technician search lists tech1; the job becomes ASSIGNED. |
| ☐ | E2 ★ | officer1 | Work orders → open the ANTI_TAMPER job from D1. | Premise and district of meter `NET-0004` shown. **Assign** it to tech1 tomorrow, 12:00–13:00. |
| ☐ | E3 ★ | officer1 | Filter Work orders by district **Λευκωσία**. | Both jobs listed. |
| ☐ | E4 ★ | officer1, then officer2 | **GDPR review** → consumer1's request (C11). officer1: UNDER_REVIEW, then PRE_APPROVED. Try **APPROVED** as officer1. Then log in as officer2 and approve. | The request shows consumer1's user id. officer1's final approval is refused (two-person rule); officer2's works. History lists every stage. |
| ☐ | E5 | officer1 | **Technician approvals** → the PENDING technician of B2: reject, then approve its documents / account as far as the uploads allow. | Statuses change; history kept. |
| ☐ | E6 | officer1 | **Remote commands**: approve a pending command if one exists, then dispatch. | The status moves on and the attempts are counted. |
| ☐ | E7 | officer1 | **Catalogs**: add a service type "TEST v7" (fee 1) and an OBIS code `99.9.9`. | Both added. |
| ☐ | E8 ★ | officer1 | **Statistics** for the last 60 days. | Meters by district (Λευκωσία, Λεμεσός, Λάρνακα), consumption by month and district, and **events by type with severity** filled. |
| ☐ | E9 | officer1 | **Accounts and organizations**, **Audit log**. | Lists open; the audit log shows today's logins and the actions above. |
| ☐ | E10 | officer1 | Open `…/mdms/consumer/` directly. | 403 Access denied. |

## F. Technician (`tech1@mdms.cy`)

| ✓ | ID | Steps | Expected |
|---|---|---|---|
| ☐ | F1 ★ | **Availability**: add a slot in 3 days' time, 08:00–16:00, district **Λεμεσός**. | Saved and listed. (The district list comes from the new DISTRICT table.) |
| ☐ | F2 | **My jobs**: the TECHNICAL_CHECK of E1 → Accept → Start → Complete with findings "ok". | The states change; COMPLETED. The job's History lists every step. |
| ☐ | F3 ★ | My jobs: the ANTI_TAMPER of E2 → Accept → Start → Complete with "Who to notify" = `Αστυνομία, Τμήμα Απωλειών ΔΣΔ`. | COMPLETED. (Now stored as 2 separate recipients.) |
| ☐ | F4 ★ | officer1 → Work orders → open the ANTI_TAMPER job. | The findings and the full history up to COMPLETED are shown. |
| ☐ | F5 | My profile → Show my photo. | The photo appears. |

## G. TSO (`tso@mdms.cy`)

| ✓ | ID | Steps | Expected |
|---|---|---|---|
| ☐ | G1 | Transformer tree; Current state. | Tree indented by level; each parent's import is the sum of its children. |
| ☐ | G2 ★ | **Frequency**: record **50.40 Hz** for the root transformer at the current slot. | Saved. A `FREQUENCY_DEVIATION` event with a **CRITICAL** badge appears in the list. |
| ☐ | G3 | **Remote shedding** for a level-1 transformer: check, then confirm. | "n commands were created" = its active meters. |
| ☐ | G4 | **Map**: click a rectangle, a meter, and an empty spot. | Popups with the state; nothing at the empty spot. |

## H. Market

| ✓ | ID | Account | Steps | Expected |
|---|---|---|---|---|
| ☐ | H1 ★ | `billing@eacsupply.cy` | **Portfolio**. | Rows **per district** (Λευκωσία, Λεμεσός, Λάρνακα) with premises, prosumers and meters. |
| ☐ | H2 | `billing@eacsupply.cy` | Day-Ahead for October 2026, Intraday for 30/10/2026, "Same data as JSON". | Tables; Intraday rows provisional; JSON opens. |
| ☐ | H3 | `billing@eacsupply.cy` | **Customer bills**. | Bills, with no consumer ids shown. |
| ☐ | H4 | `desk@flexpool.cy` | Market menu; Portfolio. | No "Customer bills"; the portfolio is the aggregator's premises per district. |

## I. Administrator (`admin@mdms.cy`)

| ✓ | ID | Steps | Expected |
|---|---|---|---|
| ☐ | I1 | Accounts and organizations: filter by role, by approval status, search an email. | Correct filtering. |
| ☐ | I2 | Audit log; Statistics. | They open; the actions of this session are in the audit log. |

---

**When you are done:**

1. Note any row that failed, with the exact message.
2. Tell me so I can rebuild `ichara09`, which restores the clean demo data for grading.

The automatic run (all pages timed, every procedure timed on SQL2025, connect / smoke / crawl) is reported
separately in `evidence/testing-v7/`.
