# QA Engineer Take-home – Algohire Technologies

Candidate: Harish Lenkalapalli

## Index

| # | Deliverable | Location |
|---|-------------|----------|
| 1 | Report: Parts 1, 2, 4 (findings), 6, 7 | [report/report.pdf](report/report.pdf) |
| 2 | Test cases (Part 3) | [test-cases/test-cases.xlsx](test-cases/) |
| 3 | Postman collection + environment (secrets blanked) | [api/](api/) |
| 4 | SQL queries with explanations (Part 5) | [sql/queries.sql](sql/queries.sql) |
| 5 | SQL setup script / query outputs | [sql/schema_and_data.sql](sql/schema_and_data.sql), [sql/audit_outputs.txt](sql/audit_outputs.txt) |
| 6 | Evidence (named by bug / test ID) | [evidence/](evidence/) |
| 7 | Automation (bonus) | [automation/](automation/) |
| 8 | Walkthrough video | TODO: Loom / Drive link |

## Scope

- Website: https://automationintesting.online (public site + admin) – TODO: confirm hosted vs local restful-booker-platform
- API: https://restful-booker.herokuapp.com (docs: /apidoc/index.html)
- Data: provided booking DB, run on PostgreSQL 16 (also verified on db-fiddle – TODO)
- Out of scope: load, security attacks, scraping (per brief)

## Environment

| Item | Value |
|------|-------|
| OS | TODO (e.g. Windows 11 23H2) |
| Browser(s) | TODO (e.g. Chrome 131, Firefox 133) |
| Device / viewport | TODO (desktop 1920x1080, mobile emulation 390x844) |
| Tools | Postman TODO version, PostgreSQL 16, Playwright TODO version |
| Test window | TODO dates and times (IST) |

## AI tools used (≤ 5 lines)

TODO – e.g. "Used Claude to draft SQL audit queries and the repo skeleton. Every query was run and its output checked
by hand against the inserted rows; one bug it introduced (NULL handling in the March nights query) was caught and fixed.
All website/API findings come from my own sessions, with evidence in /evidence."
