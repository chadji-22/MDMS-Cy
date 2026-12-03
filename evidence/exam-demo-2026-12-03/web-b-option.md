# Option (b): web pages for meter replacement and GDPR execution, local test of 3/12/2026

Setup: local containers `mdms-sql` + `mdms-web-local` (http://127.0.0.1:8081, sources/ mounted), database `mdms2` = build_all.sql + sql/seed_exam_demo.sql.
HTTP requests with curl (login, CSRF token, form posts), the way a browser sends them. `php -l` passes on the 3 changed files.

Replacement (technician/replace-meter.php, new; link "Replace meter" on My Jobs for ACCEPTED / IN_PROGRESS REPLACEMENT jobs):
- tech2 My Jobs shows `replace-meter.php?id=16`; GET 200 shows SN-2025-0102, coordinates and type prefilled; job 1 (an INSTALLATION) -> 400
- empty serial -> 200 with the form error, nothing written; valid post -> 303 to meter-certificates.php?id=16,
  flash "Meter #15 removed; new meter #16 registered and pending approval"
- page again -> "already replaced ... Certificates of the new meter #16"; a second post on the REMOVED meter writes nothing
- 3 PDF certificates uploaded (303 each), officer2 approves them and activates meter 16 (303) -> 15 REMOVED, 16 ACTIVE

GDPR (staff/gdpr.php; new step "Execute request" for APPROVED requests, with a required confirmation box):
- officer1 final approval -> 403 (two-person rule); officer2 -> 303 APPROVED
- page shows the Execute button and the confirmation box (no comment field); execute without the box -> 400
- execute with the box -> 303, flash "GDPR request executed: 384 detailed readings deleted.", status EXECUTED
- execute again -> 409; consumer11 login -> 401 (account anonymized)

Local-only note: sources/var/meter-certificates/ did not exist in the checkout (gitignored); deploy/install.sh creates it on the server.
