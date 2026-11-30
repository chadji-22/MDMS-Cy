# Normalization of the MDMS-Cy Schema to Third Normal Form

*MDMS-Cy — EPL342 Databases, Group 10. Schema v7, 30/11/2026.*

This document records how the MDMS-Cy relational schema was checked against the normal forms of EPL342
Lectures 21–24 (Elmasri & Navathe, 7th ed., Ch. 14.1–14.5) and how it was changed. It has five parts:

1. the theory, in the terms and notation of the lectures;
2. an audit of every table: the 25 tables of schema v6 and the 31 tables of schema v7;
3. the step-by-step decomposition of the five tables that were changed;
4. the formal and measured reasons why seven performance-critical tables were kept as they are;
5. the verification evidence: builds, tests, use cases, bulk load and performance, before and after.

Lecture references give the slide number printed on the slide and the page of the PDF, e.g. *L23 slide 23-14
(PDF p.13)*. Every measured number comes from a file under `evidence/`; the file is named next to the number.

**Result in one paragraph.** Five tables broke 1NF or 3NF: `PREMISE`, `WORK_ORDER`, `EVENT`, `PAYMENT` and
`GDPR_REQUEST`. They were decomposed into six new tables: `DISTRICT`, `MUNICIPALITY`, `POSTAL_AREA`,
`WORK_ORDER_NOTIFY`, `EVENT_TYPE` and `HISTORICAL_ACCESS`. The schema went from 25 to 31 tables. Every
decomposition is lossless and preserves the dependencies. The stored procedures keep their parameters and their
result columns, so no PHP page changed. One column was added at the end of `sp_GetWorkOrderHistory`. Seven
large or historical tables were kept unsplit, each for a reason stated below.

Of the 31 final tables, 28 are in BCNF and `METER_READING` is in 3NF but not BCNF, which 3NF allows. Two tables keep one dependency each that is strictly a 3NF
exception: `EVENT` (`packet_id → meter_id`) and `TRANSFORMER` (`parent_transformer_id → level`). The audit found
these two beyond the original task list. §3.7 explains them, why they were kept, and how they would be removed.

---

## 1. Theoretical foundation (Lectures 21–24)

### 1.1 Informal design guidelines and anomalies (Lecture 21)

Before the formal theory, L21 slide 21-3 (PDF p.2) gives three informal rules for the *goodness* of a relational
schema:

* **no repetition of information** (redundancy);
* **no attributes that are mostly NULL**;
* **no need for many joins** to put an entity back together.

Elmasri & Navathe number the same ideas as Guidelines 1–4 (§14.1). Guideline 2 is "no anomalies", Guideline 3 is
"avoid NULLs", and Guideline 4 is "no spurious tuples", i.e. lossless joins.

Redundant data wastes space and causes **update anomalies** (L21 slide 21-10, PDF p.5). The lecture shows three
kinds, on the `EMP_DEPT` relation (slides 21-12 to 21-15). Here they are on the v6 `PREMISE` table, which stored
`district`, `municipality`, `parish` and `postal_code` on every premise:

| Anomaly (L21) | In v6 `PREMISE` |
|---|---|
| **Insertion** (slide 21-12): a new row must agree with the rows already stored; a fact cannot be stored on its own | `import.sql` stores postal code `2018` as *Άγιος Δημήτριος, Στρόβολος, Λευκωσία*. Nothing stopped a new premise with `2018` and *Λεμεσός*, which gives two contradictory answers to "where is 2018?". A postal area also could not be recorded before some premise used it. |
| **Deletion** (slide 21-14): deleting the last row about something loses that something | Postal code `7103` (*Απόστολος Λουκάς, Αραδίππου, Λάρνακα*) appears on one premise only. Deleting that row would lose the only record of the postal area. |
| **Modification** (slide 21-15): a repeated value must be changed in every copy | Renaming a parish meant updating every premise with that postal code. Missing one left two names for the same area. |

The same pattern showed up elsewhere in v6:

* each `EVENT` row repeated the severity of its type;
* a `WORK_ORDER` for a meter repeated the meter's premise;
* a bill `PAYMENT` repeated the bill's consumer;
* a retention `GDPR_REQUEST` repeated the meter's owner.

`PAYMENT` also had three historical-access columns. They were `NULL` on every bill payment and on every other
service payment, which breaks Guideline 3.

### 1.2 Functional dependencies (Lecture 22)

**Definition** (L22 slide 22-6, PDF p.6). Let $R = (A_1,\dots,A_n)$ and $X, Y \subseteq R$. The functional
dependency (FD) $X \rightarrow Y$ holds when the values of $X$ determine the values of $Y$ uniquely:

$$\forall t_1, t_2 \in r(R):\quad t_1[X] = t_2[X] \;\Rightarrow\; t_1[Y] = t_2[Y]$$

An FD generalizes the idea of a key: "X functionally determines Y", or "Y is functionally dependent on X".

**When an FD holds** (L22 slide 22-7, PDF p.7). FDs are part of the schema's design; the DBMS does not store them
as such. A candidate FD falls into one of three cases:

* **A.** it **holds in every** state of the database, e.g. $SSN \rightarrow Teacher$ (every FD whose left side is
  a key holds always);
* **B.** it **may hold** in a particular state, by chance, e.g. $TEXT \rightarrow COURSE$ in the sample instance;
* **C.** it **does not hold**: one counterexample state is enough, e.g. $TEACHER \;\not\rightarrow\; COURSE$
  (written `-/→` in this document).

Only case A dependencies belong to the set $F$ that drives normalization. Slide 22-4 adds that FDs "arise
explicitly from the specifications". This audit uses that rule throughout. For every candidate FD it asks two
questions:

1. Does the specification (project.pdf) or the database code force it in every state?
2. Or can a legal state with a counterexample be built?

For example, `premise_id → supplier_org_id` holds *now*, but `sp_ChangeSupplier` produces a later state with a
different supplier. A bill that recorded the old supplier is therefore not redundant (§4.6).

**Armstrong's inference rules** (L22 slides 22-9 to 22-11):

| Rule | Statement | MDMS-Cy example |
|---|---|---|
| IR1 Reflexive | $X \supseteq Y \Rightarrow X \rightarrow Y$ (trivial) | $\{meter\_id, obis\_code\} \rightarrow obis\_code$ |
| IR2 Augmentation | $X \rightarrow Y \Rightarrow XZ \rightarrow YZ$ | $postal\_code \rightarrow parish \;\Rightarrow\; \{postal\_code, address\} \rightarrow \{parish, address\}$ |
| IR3 Transitive | $X \rightarrow Y,\; Y \rightarrow Z \Rightarrow X \rightarrow Z$ | $premise\_id \rightarrow postal\_code,\; postal\_code \rightarrow district \Rightarrow premise\_id \rightarrow district$ |
| IR4 Decomposition | $X \rightarrow YZ \Rightarrow X \rightarrow Y,\; X \rightarrow Z$ (right side only) | $postal\_code \rightarrow \{parish, municipality\} \Rightarrow postal\_code \rightarrow parish$ |
| IR5 Union | $X \rightarrow Y,\; X \rightarrow Z \Rightarrow X \rightarrow YZ$ | $event\_type \rightarrow severity,\; event\_type \rightarrow description \Rightarrow event\_type \rightarrow \{severity, description\}$ |
| IR6 Pseudotransitivity | $X \rightarrow Y,\; WY \rightarrow Z \Rightarrow WX \rightarrow Z$ | $packet\_id \rightarrow \{meter\_id, reading\_timestamp\},\; \{meter\_id, obis\_code, reading\_timestamp\} \rightarrow reading\_id \Rightarrow \{packet\_id, obis\_code\} \rightarrow reading\_id$ |

IR1–IR3 are **sound** (correct in every state) and **complete** (every implied FD can be derived with them)
(slide 22-10). IR4–IR6 are derived from IR1–IR3 (slide 22-12).

**Closures** (L22 slide 22-13, PDF p.13).

* $F^+$ is the set of all FDs implied by $F$ (by repeated use of IR1–IR6).
* $X^+$ is the set of all attributes that depend on $X$.

$X^+$ is computed with the algorithm of the slide:

```
1) X+ := X
2) repeat
3)    old_X+ := X+
4)    for each FD Y → Z in F do
5)       if Y ⊆ X+ then X+ := X+ ∪ Z
6) until (old_X+ == X+)
```

If $X^+$ contains every attribute of $R$, then $X$ is a superkey. If no proper subset of $X$ has that property,
$X$ is a **candidate key** (slide 22-14). §3 uses the algorithm for every changed table. It also uses one
shortcut: an attribute that appears on no right-hand side of $F$ must belong to every key.

**Cover and equivalence** (L22 slide 22-15, PDF p.15).

* $F$ **covers** $G$ when $G^+ \subseteq F^+$, i.e. every FD of $G$ can be inferred from $F$.
* $F$ and $G$ are **equivalent** when $F^+ = G^+$, i.e. each covers the other.

Dependency preservation (§1.4) is a statement of this kind.

### 1.3 Normal forms (Lectures 23–24)

**Hierarchy** (L23 slide 23-4, PDF p.4): $1NF \supseteq 2NF \supseteq 3NF \supseteq BCNF \supseteq 4NF \supseteq 5NF$.
In practice 3NF or BCNF is the target.

**Definitions used by the normal forms** (L23 slides 23-5 to 23-7):

* **Prime (key) attribute**: a member of *some* candidate key. A **non-prime** attribute belongs to no candidate key.
* **Full FD** $Y \rightarrow Z$: removing any attribute from $Y$ breaks it. **Partial FD**: some attribute can be
  removed and the FD still holds.
* **Transitive FD** $X \rightarrow Z$: it follows from $X \rightarrow Y$ and $Y \rightarrow Z$, where $Y$ is a set
  of **non-key** attributes. If $Y$ is prime, the chain is *not* a transitive dependency (slide 23-7, footnote).

**The normal forms:**

| NF | Definition (lecture) | Decomposition rule (lecture) |
|---|---|---|
| **1NF** | No attribute is multivalued or composite; only atomic values (L23 slide 23-8, PDF p.8). | Turn each value of a multivalued attribute into a new tuple (slide 23-8). |
| **2NF** | 1NF, and every non-prime attribute is **fully** functionally dependent on the key (slide 23-12, PDF p.11). | For each partial $X \rightarrow Y$ ($X$ part of the key), create $R(X, Y)$ and keep $X$ in the original (slide 23-13, PDF p.12). |
| **3NF** | 2NF, and no non-prime attribute is **transitively** dependent on any key (slide 23-14, PDF p.13). | For each violating $X \rightarrow Y \rightarrow Z$ ($Y$ non-key), create $R_1(X, Y)$ and $R_2(Y, Z)$, with $Y$ as a foreign key in $R_1$ (slide 23-16, PDF p.14). |
| **BCNF** | For every non-trivial $X \rightarrow A$ in $R$, $X$ is a superkey of $R$ (L24 slide 24-5, PDF p.4). | For each $X \rightarrow Y$ with $X$ not a superkey, create $R(X, Y)$ and keep $X$ as a foreign key (slide 24-8, PDF p.7). |

Slide 23-14 also notes the following: *"when the final referenced attribute is PRIME, the relation is in 3NF"*.
This is the general definition of Elmasri & Navathe §14.4:

> $R$ is in 3NF if, for every non-trivial FD $X \rightarrow A$ in $R$, either **(a)** $X$ is a superkey of $R$, or
> **(b)** $A$ is a prime attribute of $R$.

BCNF drops clause (b). L24 slide 24-7 (PDF p.6) gives a relation that is in 3NF but not in BCNF:
$\{Student, Course\} \rightarrow Instructor$ and $Instructor \rightarrow Course$. `METER_READING` is the same
case (§4.1).

L23 slide 23-17 (PDF p.15) sums the forms up as "no multivalues; no partial dependencies on keys; no transitive
dependencies from non-keys to non-keys". L24 slide 24-10 (PDF p.9) states the goal in W. Kent's words (1992):
*"every attribute must depend on the key, the whole key, and nothing but the key."*

The lectures' running example is exactly the MDMS-Cy case:

* $ZIP \rightarrow TOWN$ causes redundancy (L22 slide 22-5, L23 slide 23-3);
* *Αγλαντζιά (AREA) ⇒ Λευκωσία (COUNTY)* is the example of a BCNF decomposition (L24 slide 24-8).

Αγλαντζιά is premise 3 of `import.sql`.

### 1.4 Lossless join and dependency preservation

L24 slide 24-10 lists two more properties a decomposition must have, **lossless join** and **dependency
preservation**. Elmasri & Navathe 7th ed. define them in §15.2.

* **Lossless (non-additive) join.** Replace $R$ by $\{R_1, R_2\}$. The natural join $R_1 \bowtie R_2$ must return
  exactly the original tuples, with no spurious ones (Guideline 4). The binary test (Property NJB) is that the
  decomposition is lossless if and only if
  $(R_1 \cap R_2) \rightarrow (R_1 - R_2) \in F^+$ or $(R_1 \cap R_2) \rightarrow (R_2 - R_1) \in F^+$.
  In words: **the common attribute is a key of one of the two relations.** In SQL, a foreign key from the other
  relation on that attribute also guarantees that no tuple is lost in the join.
* **Dependency preservation.** Let $F_i$ be the FDs of $F^+$ that use only attributes of $R_i$. The decomposition
  preserves dependencies when $(F_1 \cup \dots \cup F_m)^+ = F^+$, i.e. the projected sets are *equivalent* to $F$
  in the sense of slide 22-15. Each FD can then be enforced inside one table, with a key or unique constraint,
  without a join.

The 3NF decomposition of slide 23-16 always gives both properties. BCNF can lose dependency preservation, as
slide 24-7 shows: $\{Student, Course\} \rightarrow Instructor$ lies in no single result relation. This is why §4.1
keeps `METER_READING` in 3NF rather than BCNF.

---

## 2. Audit of all tables (25 in v6 → 31 in v7)

Reading the table:

* **Keys** are the candidate keys; their attributes are the prime attributes, and every other attribute is non-prime.
* The **FD** column lists the dependencies beyond the keys. Every key determines all attributes of its table, so
  those FDs are not repeated.
* "v6 NF" is the highest form the v6 table reached; "v7 NF" is the form after the change.
* Filtered unique indexes (`WHERE ... IS NOT NULL`) are not candidate keys, because the attributes are nullable.

| # | Table | Candidate keys | Other non-trivial FDs in $F$ | v6 NF | v7 NF | Action |
|---|---|---|---|---|---|---|
| 1 | `ROLE` | {role_code} | — | BCNF | BCNF | unchanged |
| 2 | `ORGANIZATION` | {organization_id}, {name} | — | BCNF | BCNF | unchanged |
| 3 | `USER_ACCOUNT` | {user_id}, {email} | — | BCNF | BCNF | **kept** (§4.5) |
| 4 | `TECHNICIAN_AVAILABILITY` | {user_id, avail_date, start_time} | — | BCNF | BCNF | `district` now a FK to `DISTRICT` (fixed CHECK list removed) |
| 5 | `TRANSFORMER` | {transformer_id}, {name} | parent_transformer_id → level (TR09) | 2NF\* | 2NF\* | unchanged; exception explained in §3.7 |
| 6 | `PREMISE` | {premise_id} | postal_code → {parish, municipality, district} | 2NF | BCNF | **decomposed** (§3.1) |
| 7 | `METER_TYPE` | {meter_type_id}, {type_name} | — | BCNF | BCNF | unchanged |
| 8 | `METER` | {meter_id}, {serial_number}, {network_id} | — | BCNF | BCNF | unchanged |
| 9 | `DOCUMENT` | {document_id}, {doc_type, doc_code} | — | BCNF | BCNF | unchanged |
| 10 | `OBIS_CODE` | {obis_code} | — | BCNF | BCNF | unchanged |
| 11 | `TELEMETRY_PACKET` | {packet_id} | — (`meter_network_id` is the header as received, §4.2) | BCNF | BCNF | **kept** (§4.2) |
| 12 | `METER_READING` | {reading_id}, {meter_id, obis_code, reading_timestamp} | packet_id → {meter_id, reading_timestamp} (right side prime) | 3NF | 3NF | **kept** (§4.1) |
| 13 | `TRANSFORMER_READING` | {transformer_reading_id}, {transformer_id, obis_code, reading_timestamp} | — | BCNF | BCNF | unchanged |
| 14 | `AGGREGATE` | {aggregate_id} (+ one unique key per owner kind, filtered) | — | BCNF | BCNF | **kept** (§4.4) |
| 15 | `TRANSFORMER_CURRENT_STATE` | {state_id}, {transformer_id, obis_code} | — | BCNF | BCNF | **kept** (§4.3) |
| 16 | `EVENT` | {event_id} | event_type → severity; packet_id → meter_id | 2NF | 2NF\* | **decomposed** (§3.3); one exception left (§3.7) |
| 17 | `NOTIFICATION` | {notification_id}, {event_id, channel} | — (`recipient` is the address at send time, §4.7) | BCNF | BCNF | **kept** (§4.7) |
| 18 | `SERVICE_TYPE` | {service_type_id}, {service_name} | — | BCNF | BCNF | unchanged |
| 19 | `WORK_ORDER` | {work_order_id} | persons_to_notify multivalued; meter_id → premise_id | **not 1NF** | BCNF | **decomposed** (§3.2) |
| 20 | `REMOTE_COMMAND` | {command_id} | — | BCNF | BCNF | unchanged |
| 21 | `TARIFF` | {tariff_id}, {tariff_name, valid_from} | — | BCNF | BCNF | unchanged |
| 22 | `BILL` | {bill_id} | — (`user_id`, `supplier_org_id` and the dates are recorded at issue, §4.6) | BCNF | BCNF | **kept** (§4.6) |
| 23 | `PAYMENT` | {payment_id} | bill_id → user_id | 2NF | BCNF | **decomposed** (§3.4) |
| 24 | `GDPR_REQUEST` | {gdpr_request_id} | meter_id → user_id (retention requests) | 2NF | BCNF | **changed** (§3.5) |
| 25 | `AUDIT_LOG` | {log_id} | — | BCNF | BCNF | unchanged |
| 26 | `DISTRICT` *(new)* | {district_name} | — | — | BCNF | from `PREMISE` / `TECHNICIAN_AVAILABILITY` |
| 27 | `MUNICIPALITY` *(new)* | {municipality_id}, {municipality_name, district_name} | — | — | BCNF | from `PREMISE` |
| 28 | `POSTAL_AREA` *(new)* | {postal_code} | — | — | BCNF | from `PREMISE` |
| 29 | `EVENT_TYPE` *(new)* | {event_type} | — | — | BCNF | from `EVENT` |
| 30 | `WORK_ORDER_NOTIFY` *(new)* | {work_order_id, recipient} | — | — | BCNF | from `WORK_ORDER` (1NF) |
| 31 | `HISTORICAL_ACCESS` *(new)* | {payment_id} | — | — | BCNF | from `PAYMENT` |

\* In 3NF except for one dependency on a copied (EVENT) or derived (TRANSFORMER) value, kept on purpose (§3.7).

**Why the v6 tables with one transitive FD were already in 2NF.** Their only candidate key has a single
attribute, so no FD can be partial (L23 slide 23-6). The tables marked "unchanged" were checked the same way,
with the following results:

* Every determinant is a key.
* No candidate FD holds in every state:
  * `METER`: `(latitude, longitude) -/→ transformer_id`, because the installer may give the transformer explicitly
    and geofence rectangles may overlap;
  * `DOCUMENT`: `doc_type` restricts the kind of owner through a CHECK, but determines no attribute value;
  * `AUDIT_LOG`: `user_id -/→ actor_type`, because the CHECK allows a user id on SYSTEM rows.

---

## 3. The five changed tables, step by step

### 3.1 `PREMISE` → `PREMISE` + `POSTAL_AREA` + `MUNICIPALITY` + `DISTRICT`

**Before (v6).**
`PREMISE(premise_id, address, latitude, longitude, usage_type, district, municipality, parish, postal_code,
prosumer_scheme, monthly_threshold_kwh, user_id, supplier_org_id, aggregator_org_id)`, with `CHECK (district IN
(...6 names...))`. The same list of six names was repeated in `TECHNICIAN_AVAILABILITY` and in three procedures.

**FD set.**
$F = \{\; FD_1: premise\_id \rightarrow R,\;\; FD_2: postal\_code \rightarrow \{parish, municipality, district\} \;\}$

$FD_2$ is a fact about postal areas, not about premises: a Cyprus postal code names one area (the ZIP → TOWN rule of
L22 slide 22-5). v6 did not enforce it, which is exactly the insertion anomaly of §1.1.

The analysis does **not** assume $municipality \rightarrow district$, because a locality name may repeat in two
districts. A municipality is identified by the pair *(municipality, district)* (step 2 below).

**Keys** (algorithm of slide 22-13):

* $\{premise\_id\}^+ = R$, so $premise\_id$ is a superkey. It appears on no right-hand side, so it belongs to every
  key. Hence **{premise_id} is the only candidate key**, and the only prime attribute.
* $\{postal\_code\}^+$: start with $\{postal\_code\}$. $FD_2$ applies, giving $\{postal\_code, parish,
  municipality, district\}$. No FD adds anything more. This is $\neq R$, so postal_code is **not** a key.

**Violation of 3NF.**

* $premise\_id \rightarrow postal\_code$ ($FD_1$, IR4) and $postal\_code \rightarrow district$ ($FD_2$, IR4).
* $postal\_code \not\rightarrow premise\_id$, because $premise\_id \notin \{postal\_code\}^+$.
* So $premise\_id \rightarrow district$ is **transitive through a non-key** (slide 23-7). Since $district$ is
  non-prime, **PREMISE ∉ 3NF** (slide 23-14).
* By the general definition: in $FD_2$, $X = postal\_code$ is not a superkey and $A = district$ is not prime.
* PREMISE ∈ 2NF, because the key has one attribute.

**Decomposition.**

1. **3NF step** (slide 23-16, with $X = premise\_id$, $Y = postal\_code$, $Z = \{parish, municipality, district\}$):
   * $R_1 =$ `PREMISE(premise_id, address, latitude, longitude, usage_type, postal_code, prosumer_scheme,
     monthly_threshold_kwh, user_id, supplier_org_id, aggregator_org_id)`, with `postal_code` as a FK;
   * $R_2 = (postal\_code, parish, municipality, district)$, key $\{postal\_code\}$.
2. **The municipality as an entity.** A municipality has several postal codes, so $R_2$ repeats "municipality *M*
   is in district *D*" once per postal code. We give the municipality its own identifier `municipality_id`,
   with alternate key *(municipality_name, district_name)*. This is the AREA ⇒ COUNTY example of L24 slide 24-8.
   In $R_2$ extended with that identifier, $postal\_code \rightarrow municipality\_id \rightarrow district$ is
   transitive through a non-prime attribute. So $R_2$ is split again (slide 23-16), into
   `POSTAL_AREA(postal_code, parish, municipality_id)` and `MUNICIPALITY(municipality_id, municipality_name,
   district_name)`.
3. **The district domain.** `DISTRICT(district_name)` holds the six districts once. It replaces two identical CHECK
   lists and three hard-coded lists in procedures (no repetition, L21 slide 21-3). It is referenced by
   `MUNICIPALITY` and `TECHNICIAN_AVAILABILITY`.

**Result (create.sql §3).**

| Relation | PK | FK / CHECK / UNIQUE | NF |
|---|---|---|---|
| `DISTRICT(district_name)` | district_name | 6 reference rows (create.sql §12) | BCNF (all-key) |
| `MUNICIPALITY(municipality_id, municipality_name, district_name)` | municipality_id | `UQ (municipality_name, district_name)`; FK → DISTRICT | BCNF: both determinants are keys |
| `POSTAL_AREA(postal_code, parish, municipality_id)` | postal_code | `CHECK postal_code LIKE '[0-9]{4}'`; FK → MUNICIPALITY | BCNF |
| `PREMISE(…, postal_code, …)` | premise_id | FK `FK_PREMISE_postal_area` → POSTAL_AREA | BCNF |

**Lossless join** (NJB, §1.4):

* $R_1 \cap R_2 = \{postal\_code\}$, the key of POSTAL_AREA.
* $POSTAL\_AREA \cap MUNICIPALITY = \{municipality\_id\}$, the key of MUNICIPALITY.
* $MUNICIPALITY \cap DISTRICT = \{district\_name\}$, the key of DISTRICT.

Each step is therefore lossless. The NOT NULL foreign keys also guarantee that every premise finds its area in the
join.

**Dependency preservation.** The projected sets are:

* $F_{PREMISE} = \{premise\_id \rightarrow R_1\}$
* $F_{POSTAL\_AREA} = \{postal\_code \rightarrow \{parish, municipality\_id\}\}$
* $F_{MUNICIPALITY} = \{municipality\_id \rightarrow \{municipality\_name, district\_name\},\; \{municipality\_name,
  district\_name\} \rightarrow municipality\_id\}$

They imply $F$:

* $FD_2$ follows by IR3: $postal\_code \rightarrow municipality\_id \rightarrow \{municipality\_name, district\}$,
  then IR5 with $postal\_code \rightarrow parish$.
* $FD_1$ follows by IR3 and IR5 through $premise\_id \rightarrow postal\_code$.

Conversely, every projected FD is in $F^+$ once $municipality\_id$ is added as the identifier of
*(municipality, district)*. The sets are equivalent (slide 22-15), and each FD is enforced by one PRIMARY KEY or
UNIQUE constraint.

**Enforcing $FD_2$ in the code.** The internal procedure `sp__UsePostalArea` (procedures_00_internal.sql) is called
by `sp_AddPremise` and `sp_UpdatePremise` inside their transactions:

* a new municipality or postal code is inserted;
* a postal code that is already known but given with another parish, municipality or district is **refused with
  50004**, e.g. *"postal code 2018 is Άγιος Δημήτριος, Στρόβολος, Λευκωσία."*

`UPDLOCK, HOLDLOCK` on the lookup stop two concurrent premises from inserting the same new code. Both procedures
keep their parameters `@district, @municipality, @parish, @postal_code`, so `consumer/index.php` is unchanged.

**Tests** (tests.sql section N): **N2** and **N2b** show the insertion anomaly refused. **N3** shows that the code is
reused without a new row, and that **one** `UPDATE POSTAL_AREA` reaches every premise with that code, so the update
anomaly is gone. **N4a** and **N4b** show an unknown district refused by the procedure (50004) and by the FK (547).

**Code changed.**

* Views `view_PREMISE_METER`, `view_METER_LOCATION` and `view_OPEN_WORK_ORDER` now join PREMISE → POSTAL_AREA →
  MUNICIPALITY and return the same `district`, `municipality`, `parish` and `postal_code` columns.
* So do `sp_AssignWorkOrder`, `sp_ListWorkOrders`, `sp_GetMeter`, `sp_GetPortfolioSummary` and
  `sp_ReportSystemStatistics`.
* `sp_SetAvailability` validates the district against DISTRICT.
* `sp_GenerateSyntheticData` first creates one synthetic municipality and 50 postal codes per district, in code
  blocks the demo data does not use (x900–x949). Every synthetic code therefore names exactly one area.
* The Lab 7 procedure `sp_PremisesByDistrict` (`phaseB/web/mdms_lab7.sql`, outside the build) was rewritten the same
  way.

### 3.2 `WORK_ORDER` → `WORK_ORDER` + `WORK_ORDER_NOTIFY` (1NF and 3NF)

**Before (v6).**
`WORK_ORDER(work_order_id, work_type, origin, description, status, created_at, scheduled_start, scheduled_end,
accepted_at, completed_at, findings, evidence_path, persons_to_notify, requested_by_user_id, technician_user_id,
premise_id, meter_id, event_id, service_type_id)`, with `CHECK (premise_id IS NOT NULL OR meter_id IS NOT NULL)`.

**1NF violation.** `persons_to_notify NVARCHAR(500)` held a list. After the anti-tamper job of select.sql (UC-14)
it held `'Αστυνομία, Τμήμα Απωλειών ΔΣΔ'`: two recipients in one value. That is a multivalued attribute, so
**WORK_ORDER ∉ 1NF** (L23 slide 23-8). It also meant:

* a single recipient could not be searched, deduplicated or counted without parsing text;
* the 500-character limit applied to the list, not to the person.

**Fix** (rule of slide 23-8, one tuple per value): `WORK_ORDER_NOTIFY(work_order_id, recipient)`, key = both
attributes. It is an all-key relation, so BCNF.

* It is lossless: $work\_order\_id$ is the key of WORK_ORDER, and the FK (`ON DELETE CASCADE`) ties every recipient
  to an existing job.
* `sp_CompleteWorkOrder` keeps `@persons_to_notify NVARCHAR(500)`. It splits the text on `,` and `;` with
  `STRING_SPLIT`, trims each entry, drops empty ones and duplicates, rejects entries over 150 characters, and inserts
  the rows in the same transaction.
* An anti-tamper job whose text contains only separators is refused (50004).
* `sp_GetWorkOrderHistory` rebuilds the list with `STRING_AGG(recipient, N', ')` in a new **last** column,
  `persons_to_notify`. In v6 no procedure returned the list at all.

**FD set (3NF part).**
$F \supseteq \{\; work\_order\_id \rightarrow R,\;\; meter\_id \rightarrow premise\_id \;\}$

The second FD comes from METER, where meter_id is the key, and it holds in every state:

* no procedure changes `METER.premise_id`, and a replaced meter keeps its row (§2.3 p.8 of the specification);
* every v6 path that stored both columns copied or checked the meter's premise: `sp_CreateWorkOrder` and
  `sp_SubmitServiceRequest` (50004 "the meter is not on this premise"), and the trigger TR20 (`m.premise_id`).

**Keys.** work_order_id appears on no right-hand side and $\{work\_order\_id\}^+ = R$, so it is the only candidate
key. $\{meter\_id\}^+ = \{meter\_id, premise\_id\} \neq R$, so meter_id is not a key; meter_id and premise_id
are non-prime.

**Violation.** $work\_order\_id \rightarrow meter\_id \rightarrow premise\_id$, with meter_id non-key, so the
dependency is transitive and **∉ 3NF**. The table itself accepted a job with meter *m* of premise *P1* and
`premise_id = P2`, two contradictory facts; only procedure code prevented it. After `sp_InstallMeter`, an
installation job held both columns.

**Decomposition** (slide 23-16, $X = work\_order\_id$, $Y = meter\_id$, $Z = premise\_id$):

* $R_1 =$ WORK_ORDER with meter_id;
* $R_2 = (meter\_id, premise\_id)$, which is already a projection of `METER`, so no table was added.

A job that has no meter yet (an INSTALLATION before the meter is fitted) has no $Y$, so it keeps premise_id. The
target becomes an exclusive choice:

```sql
CONSTRAINT CK_WORK_ORDER_target CHECK ((meter_id IS NOT NULL AND premise_id IS NULL)
                                    OR (meter_id IS NULL AND premise_id IS NOT NULL))
```

This is not a projection of *every* tuple into two tables. The value is removed exactly where it is derivable.

* **Lossless.** The premise of a job is `COALESCE(w.premise_id, m.premise_id)` from `WORK_ORDER ⟕ METER ON
  meter_id`. The common attribute meter_id is the key of METER, and `FK_WORK_ORDER_meter` guarantees the row exists.
* **Dependency preserving.** $meter\_id \rightarrow premise\_id$ lives in METER (its key), and
  $work\_order\_id \rightarrow meter\_id$ lives in WORK_ORDER. IR3 gives back
  $work\_order\_id \rightarrow premise\_id$.

**Other candidate FDs, rejected** (case C of slide 22-7):

* `event_id -/→ meter_id`: `sp_CreateWorkOrder` accepts an event together with any meter, so an officer may inspect
  a neighbouring meter.
* `work_type -/→ service_type_id`: a consumer's TECHNICAL_CHECK carries the METER_CHECK fee, an officer's does not.

**Code changed.**

* `sp_SubmitServiceRequest`, `sp_CreateWorkOrder` and TR20 (`tr_EVENT_work_order`) store `premise_id` only when
  there is no meter.
* `sp_InstallMeter` sets `meter_id = @new, premise_id = NULL` in the same UPDATE.
* `sp_ListMyWorkOrders` (consumer branch) now gets the premise through the meter. `view_OPEN_WORK_ORDER`,
  `sp_ListWorkOrders`, `sp_AssignWorkOrder` and `sp_GetWorkOrderHistory` already used the COALESCE.
* Scripts that looked jobs up by `premise_id` (tests.sql B1, select.sql UC-05) now use the COALESCE.

**Tests.**

* **N5a**: a direct INSERT with both columns is rejected by `CK_WORK_ORDER_target` (547).
* **N5b**: a job created on a meter stores `premise_id = NULL`, and `sp_ListWorkOrders` still returns its premise
  and district.
* **N6**: `' Officer A ; police@cy.gov,, officer a ,  '` becomes **2** rows, *Officer A* and *police@cy.gov*.
* **N6b**: an anti-tamper job with separators only is refused with 50004.

### 3.3 `EVENT` → `EVENT` + `EVENT_TYPE`

**Before (v6).**
`EVENT(event_id, event_timestamp, event_type, severity, description, meter_id, transformer_id, packet_id)`, with
`CHECK (severity IN ('INFO','WARNING','CRITICAL'))`.

**FD set.**
$F \supseteq \{\; event\_id \rightarrow R,\;\; event\_type \rightarrow severity,\;\; meter\_id \rightarrow
transformer\_id,\;\; packet\_id \rightarrow meter\_id \;\}$

* $event\_type \rightarrow severity$ holds in every state. Each of the code paths that create events wrote one
  fixed severity literal per type, and no type was ever written with two severities. There are **13** event
  types, not 12 as the task statement said:
  * **INFO**: `THRESHOLD_EXCEEDED`, `UNSUPPORTED_OBIS`, `DUPLICATE_READING`;
  * **WARNING**: `COMMAND_FAILED`, `VOLTAGE_SAG`, `VOLTAGE_SWELL`, `PHASE_UNBALANCE`, `TECHNICAL_LOSS_HIGH`,
    `PACKET_UNMATCHED`, `PACKET_COMM_ERROR`, `PACKET_QUARANTINED`;
  * **CRITICAL**: `TAMPER_ALERT`, `FREQUENCY_DEVIATION`.
* $meter\_id \rightarrow transformer\_id$ comes from METER, whose `transformer_id` no procedure changes.

**Keys.** {event_id} is the only candidate key. A packet can raise several events, and the other attributes repeat.
$\{event\_type\}^+ = \{event\_type, severity\} \neq R$, so event_type is not a key.

**Violation.** $event\_id \rightarrow event\_type \rightarrow severity$, with event_type non-key and severity
non-prime, so **EVENT ∉ 3NF**. Anomalies:

* the severity of a type could not be changed in one place (update);
* a type could not exist before its first event (insertion);
* nothing stopped a `TAMPER_ALERT` from being stored as INFO, which would have silently disabled TR20.

**Decomposition** (slide 23-16, $X = event\_id$, $Y = event\_type$, $Z = severity$):

* `EVENT_TYPE(event_type PK, severity CHECK IN ('INFO','WARNING','CRITICAL'), description)`, seeded with the 13
  types in create.sql §12;
* `EVENT` loses `severity` and `CK_EVENT_severity`, and gains `FK_EVENT_event_type`.

It is lossless (event_type is the key of EVENT_TYPE) and dependency preserving: $event\_type \rightarrow severity$
sits in EVENT_TYPE, and $event\_id \rightarrow severity$ follows by IR3. EVENT_TYPE is in BCNF.

**$meter\_id \rightarrow transformer\_id$.** No v6 row stored both, because grid events name the transformer and
meter events the meter. `CK_EVENT_target CHECK (NOT (meter_id IS NOT NULL AND transformer_id IS NOT NULL))` makes
that shape a rule, so the transitive copy can never be stored.

**Code changed.**

* All 15 `INSERT INTO EVENT` statements omit `severity`: the 11 of the build (procedures 02, 05, 06 and 07,
  triggers TR19 and TR21) and the 4 of tests.sql M.
* The readers join EVENT_TYPE and return `et.severity` under the same column name: `sp_GetPremiseEvents`,
  `sp_GetEvents`, `sp_ReportSystemStatistics`, the critical-event count of `sp_GetTransformerState`, and
  `sql/test_telemetry_ingest.sql`.
* TR20 checks the severity through EVENT_TYPE.
* `IX_EVENT_meter_time` now INCLUDEs `(event_type)` only. EVENT_TYPE has 13 rows, so the join costs one tiny lookup.

**Tests.**

* **N7a**: every event listed by `sp_GetEvents` carries the severity of its type, and a TAMPER_ALERT is CRITICAL.
* **N7b**: an unknown type is rejected by `FK_EVENT_event_type`.
* **N7c**: meter and transformer together are rejected by `CK_EVENT_target`.

The remaining dependency $packet\_id \rightarrow meter\_id$ is discussed in §3.7.

### 3.4 `PAYMENT` → `PAYMENT` + `HISTORICAL_ACCESS`

**Before (v6).**
`PAYMENT(payment_id, payment_date, amount, method, status, transaction_reference, access_from, access_to, user_id,
bill_id, service_type_id, access_meter_id)`. Constraints: `user_id NOT NULL`, exactly one of bill_id /
service_type_id, and `CK_PAYMENT_access`.

**FD set.**
$F \supseteq \{\; payment\_id \rightarrow R,\;\; bill\_id \rightarrow user\_id \;\}$

$bill\_id \rightarrow user\_id$ holds in every state:

* `BILL.user_id` is `NOT NULL` and is never updated;
* `sp_PayBill` refuses any payer other than the bill's consumer (50002 "not your bill");
* so a bill payment's `user_id` is always `BILL.user_id`.

**Keys.** {payment_id}. `transaction_reference` is unique only when present (a filtered index), so it is not a
candidate key. $\{bill\_id\}^+ = \{bill\_id, user\_id\} \neq R$, so bill_id is not a key.

**Violation.** $payment\_id \rightarrow bill\_id \rightarrow user\_id$, with bill_id non-key, so **PAYMENT ∉ 3NF**
(it is in 2NF). The anomaly is concrete: the v6 table accepted a direct
`INSERT` of a payment for bill *b* with the `user_id` of a consumer who does not owe it, so the payer and the bill
could disagree. Only `sp_PayBill` prevented it. Separately, `access_meter_id`, `access_from` and `access_to` apply only to *historical-access*
payments and are `NULL` on all others. In the demo data, 2 of 3 payments had all three NULL. That breaks L21
Guideline 3 (avoid NULLs).

**Decomposition.**

1. 3NF step ($X = payment\_id$, $Y = bill\_id$, $Z = user\_id$): $R_2 = (bill\_id, user\_id)$ is already a
   projection of `BILL`. A bill payment therefore stores no `user_id`. `user_id` becomes nullable, and
   `CK_PAYMENT_purpose` becomes a strict either/or:

   ```sql
   CHECK ((bill_id IS NOT NULL AND service_type_id IS NULL AND user_id IS NULL)
       OR (bill_id IS NULL AND service_type_id IS NOT NULL AND user_id IS NOT NULL))
   ```

2. Guideline 3: `HISTORICAL_ACCESS(payment_id PK/FK, meter_id FK, access_from, access_to, CHECK access_to >=
   access_from)`. It is a 1:1 vertical split, one row per historical-access payment.
   * It is lossless, because the common attribute payment_id is the key of **both** relations.
   * It preserves dependencies: $payment\_id \rightarrow \{meter\_id, access\_from, access\_to\}$ sits in
     HISTORICAL_ACCESS.
   * `IX_HISTORICAL_ACCESS_meter (meter_id, access_from, access_to)` serves `fn_CanViewReadings`.

PAYMENT and HISTORICAL_ACCESS are both in BCNF.

**Code changed.**

* `sp_PayBill` inserts `user_id = NULL`.
* `sp_BuyHistoricalAccess` inserts the PAYMENT and then its HISTORICAL_ACCESS row, in the same transaction.
* `fn_CanViewReadings` reads `HISTORICAL_ACCESS ⋈ PAYMENT` (status COMPLETED).
* `sp_GetMyBillsAndPayments` finds the payer as `COALESCE(pay.user_id, b.user_id)` and returns
  `ha.meter_id AS access_meter_id, ha.access_from, ha.access_to`. These are the same three columns that
  `consumer/history.php` and `consumer/bills.php` read.
* tests.sql C06, the direct overpayment insert, now uses `user_id = NULL`, so the trigger TR06 (51006) is still
  what it tests.

**Tests.**

* **N8a**: a service payment without a payer is rejected by `CK_PAYMENT_purpose`.
* **N8b**: no bill payment stores a user_id, the import's purchase is a HISTORICAL_ACCESS row, and it still opens
  the past readings (`fn_CanViewReadings = 1`).

### 3.5 `GDPR_REQUEST` (retention requests keep the meter only)

**Before (v6).**
`GDPR_REQUEST(gdpr_request_id, request_type, status, submitted_at, decided_at, user_id NOT NULL, meter_id)`, with
`meter_id` required for RETENTION_REDUCTION.

**FD set (retention requests).**
$meter\_id \rightarrow premise\_id \rightarrow user\_id$, through METER and PREMISE, whose keys these are. It holds in
every state the application can produce:

* `sp_SubmitGdprRequest` refuses a meter that is not the actor's (50002);
* no procedure changes `METER.premise_id` or `PREMISE.user_id`.

**Keys.** {gdpr_request_id}. $\{meter\_id\}^+ = \{meter\_id, user\_id\} \neq R$, so meter_id is not a key.

**Violation.** $gdpr\_request\_id \rightarrow meter\_id \rightarrow user\_id$, with meter_id non-key, so
**∉ 3NF** for retention rows. The v6 table accepted a direct `INSERT` of a retention request whose `user_id` was
not the owner of its meter, so the two columns could contradict each other. Only `sp_SubmitGdprRequest` prevented
it. A right-to-be-forgotten request has no meter, so no violation there.

**Change.** Each request keeps only what defines it:

```sql
CONSTRAINT CK_GDPR_REQUEST_target CHECK (
       (request_type = 'RIGHT_TO_BE_FORGOTTEN' AND user_id IS NOT NULL AND meter_id IS NULL)
    OR (request_type = 'RETENTION_REDUCTION'   AND meter_id IS NOT NULL AND user_id IS NULL))
```

The consumer of a retention request is found through the meter: `COALESCE(g.user_id, p.user_id)` over
`LEFT JOIN METER m LEFT JOIN PREMISE p`.

* **Lossless**: meter_id is the key of METER and premise_id the key of PREMISE.
* **Dependency preserving**: the two FDs sit in METER and PREMISE.
* **No information is lost.** The person who *submitted* the request is also the actor of its `SUBMIT` row in
  `AUDIT_LOG`, written by trigger TR17.

GDPR_REQUEST is in BCNF.

**Code changed.**

* `sp_SubmitGdprRequest` stores the target that matches the type. Its duplicate check compares the meter for
  retention requests and the user for right-to-be-forgotten requests.
* `sp_ExecuteGdprRequest` and `sp_ListGdprRequests` find the owner through the meter. The list still returns a
  `user_id` column.
* import.sql finds consumer 9's request by meter.

**Tests.** **N9a**: the stored row has `user_id = NULL`, and the list shows consumer 9. **N9b**: user and meter
together are rejected by `CK_GDPR_REQUEST_target`.

### 3.6 Summary of the code changes and the API

| File | Change |
|---|---|
| create.sql | 6 new tables; columns dropped (`PREMISE.district/municipality/parish`, `WORK_ORDER.persons_to_notify`, `EVENT.severity`, `PAYMENT.access_*`); new CHECKs `CK_WORK_ORDER_target`, `CK_EVENT_target`, `CK_PAYMENT_purpose`, `CK_GDPR_REQUEST_target`; new FKs; reference rows for DISTRICT and EVENT_TYPE; drop list; v7 header |
| drop.sql | the 3 new names not already in the old-name list |
| functions.sql | `fn_CanViewReadings` reads HISTORICAL_ACCESS |
| views.sql | 3 views read the area through POSTAL_AREA / MUNICIPALITY |
| triggers.sql | TR19, TR20, TR21 (event inserts; TR20 meter-only jobs) |
| procedures_00 | new internal `sp__UsePostalArea` (denied to the app role in security.sql) |
| procedures_01–12 | as listed in §3.1–3.5 |
| indexes.sql | `IX_EVENT_meter_time` without severity; new `IX_HISTORICAL_ACCESS_meter` |
| import.sql, select.sql, tests.sql, sql/*.sql | lookups by the new shapes; tests.sql section N (17 tests) |
| bulk_import.sql | 31 tables in foreign-key order; DISTRICT and EVENT_TYPE flagged as reference tables; NOTIFICATION added; `data/*.dat` re-exported (§5.4) |
| build_all.sql | table list and expected counts: **31 tables, 119 procedures, 16 indexes** (8 views, 8 + 2 functions, 24 triggers unchanged) |

**PHP compatibility.** The pages call stored procedures only. Every parameter list is unchanged. The result
columns were proven unchanged by running `select.sql`, which covers all 20 use cases, on a fresh v6 database and a
fresh v7 database with the same data, and comparing the outputs line by line. The **only** difference is the extra
last column `persons_to_notify` of `sp_GetWorkOrderHistory`
(`evidence/3NF-2026-11-30/local/07-select-v6-vs-v7-diff.txt`). PHP reads columns by name, so the extra column
breaks nothing.

The server's own metadata was also compared on the two local databases (`08-api-v6-vs-v7-diff.txt`):

* **parameters** (`sys.parameters`: name, type, length, order, OUTPUT) of all 121 procedures and functions;
* the **first result set** of every procedure (`sys.dm_exec_describe_first_result_set_for_object`);
* the **columns of the 8 views**.

The only differences are the new internal helper `sp__UsePostalArea` and the new last column of
`sp_GetWorkOrderHistory`. The server cannot describe 82 procedures in advance, because they use temporary tables
or several branches. Of the read procedures whose output this change touched, only `sp_ListMyWorkOrders` is among
them, and select.sql runs both of its branches, with identical output. The second result set of
`sp_GetMyBillsAndPayments`, which the DMV does not describe, is also identical in select.sql UC-06.

A sweep of `sources/` found no SQL on tables, only procedure calls: the pages, `src/`, the shell and Python tests,
and `dev/`.

### 3.7 Two dependencies the audit found beyond the task list

A strict, every-state reading of slide 22-7 finds two more dependencies on non-prime attributes. Neither was in the
original task. Both were **kept** for the reasons below. They are stated here so that the classification in §2 is
honest.

**(a) `EVENT`: $packet\_id \rightarrow meter\_id$.** Packets are never updated after they are inserted. Every event
that carries a `packet_id` (unsupported OBIS, duplicate, voltage, `PACKET_*`) is written with that packet's
`meter_id`. A packet can raise several events, so packet_id is not a key. Hence
$event\_id \rightarrow packet\_id \rightarrow meter\_id$ is transitive.

* **Why it is kept.** The consumer's voltage events are found by meter through `IX_EVENT_meter_time`. Removing the
  copy would force those reads through `TELEMETRY_PACKET`. That needs a new index on `TELEMETRY_PACKET(meter_id)`,
  paid on every packet insert, the busiest write in the system. The same reasoning keeps `METER_READING` whole
  (§4.1).
* **Why no anomaly can occur.** The two values are written in the same transaction and are both immutable, so they
  can never disagree.
* **How it would be removed.** Store `meter_id` only on events without a packet (a CHECK "meter XOR packet XOR
  transformer"), read the meter as `COALESCE(e.meter_id, tp.meter_id)`, and add the packet index.

**(b) `TRANSFORMER`: $parent\_transformer\_id \rightarrow level$.** Trigger TR09 forces every child to be exactly one
level below its parent, so siblings always share a level. `level` is the depth in the geofence tree (L1 … Ln of
§4.1 of the specification). It is a derived value, stored because:

* the specification names the levels;
* every geofence rule uses it (meters hang on level 1, TR08);
* computing the depth recursively in every query would cost more than storing it.

TR09 rejects any change that would make a level inconsistent, so there is no update anomaly. Removing it would mean
dropping `level` and computing it with a recursive CTE wherever it is used.

**Formula-computed dates in `BILL`** (`period_end = EOMONTH(period_start)`, `due_date = issue_date + 30` in
`sp_IssueMonthlyBills`) are treated as recorded facts, not FDs. A bill is a legal document; if the payment terms
change, bills already issued keep the dates printed on them. See §4.6.

---

## 4. Tables kept unsplit, with the formal and the measured reasons

Measurements come from three places:

* the C2/C3 evidence of 22/11, on the course server SQL Server 2022 with the C1 data set: 16,127 readings;
* the NF proof script `evidence/NF_proof_do_not_split.sql`, run on 30/11 on a local SQL Server 2022 with the course
  caps and the same C1 generator (14,093 readings). Output: `evidence/NF_proof_output.txt`;
* the 30/11 runs of §5.

**About the NF proof numbers.** On this data size most steps finish within one or two ticks of the timer, so several
`elapsed_ms` values are `0.000`. The **logical reads** (`SET STATISTICS IO`) are the reliable measure, as the C3
README also notes. Two of its comparisons do not return the same rows on both sides: 2A/2B return 38 / 8 rows and
3A/3B return 82 / 50, so they compare cost, not identical queries. Proof 5 is a calculation, not a measurement.

### 4.1 `METER_READING` (3NF, deliberately not BCNF)

**Keys.** {reading_id} and {meter_id, obis_code, reading_timestamp}, the latter enforced by `UQ_METER_READING_slot`.
Prime attributes: reading_id, meter_id, obis_code and reading_timestamp.

**FDs beyond the keys.** $packet\_id \rightarrow \{meter\_id, reading\_timestamp\}$: all readings of a packet
belong to the packet's meter and to its 15-minute slot (`@slot` in `sp_IngestTelemetryPacket`).

* packet_id is **not** a superkey, because one packet carries several OBIS values. So the table is **not in BCNF**
  (L24 slide 24-5).
* Both right-hand attributes are **prime**. Clause (b) of the 3NF definition applies, and so does the note of L23
  slide 23-14: "when the final referenced attribute is PRIME, it is 3NF". So **METER_READING ∈ 3NF**.
* This is the shape of L24 slide 24-7 ($Instructor \rightarrow Course$ with Course prime). A BCNF split would move
  meter_id away from the slot key, and $\{meter\_id, obis\_code, reading\_timestamp\} \rightarrow reading\_id$
  would no longer sit in one relation. The decomposition would not preserve dependencies (§1.4).

The other columns:

* `delta_value` is the difference between two **different** tuples (this slot and the previous one), so it is not
  an FD inside one tuple. It is a derived value, frozen when the readings are finalized.
* The VEE columns (`status`, `original_value`, `vee_rule`, `vee_note`, `is_final`, `finalized_at`,
  `edited_by_user_id`) depend on reading_id directly.

**Measured reasons to keep the columns inline.**

| Variant (NF proof, C1 data) | Logical reads | Result |
|---|---|---|
| 1A current: covering `IX_METER_READING_obis_slot` | METER_READING **9** + METER 2 | 24 rows |
| 1B without `delta_value` (recompute with LAG) | METER_READING **346** + METER 3 | 24 rows |
| 1C VEE columns in a separate table | METER_READING 9 + split table 85 + **worktable 491** | 24 rows |

* **Without the covering index (C3, 22/11, 16,127 readings).** Query A reads **391** pages without IX1 against **7**
  with it, **÷56**: the whole table against exactly the 288 rows needed (`evidence/C3/README.md`).
* **The same test on 30/11** (perf.sql PART 3, identical for v6 and v7): query A **124 → 6** pages, query B
  **347 → 9** (`evidence/3NF-2026-11-30/local/3*-perf_sql.txt`).
* **The filtered index `IX_METER_READING_not_final`** (`WHERE is_final = 0`) covers only the readings still in VEE.
  It requires `is_final` on the reading row.
* **Contention.** `PK_METER_READING` uses `OPTIMIZE_FOR_SEQUENTIAL_KEY` for last-page inserts
  (`docx/src/contention_D8.md` §1). A 1:1 VEE table would put a second last-page insert in every ingestion. This is
  reasoning, not a measurement: the evidence measured sequential ingestion only, with p95 = 13.96 ms over 1,000
  calls (C2).

### 4.2 `TELEMETRY_PACKET` (BCNF)

**Keys.** {packet_id}.

**`raw_payload` and 1NF.** The column keeps the packet *as received*, an audit record of the device's message. The
database treats it as one opaque value of its domain. It is never queried by element; the values are parsed once at
ingestion into `METER_READING`, where each OBIS value is an atomic attribute. For COMM_ERROR packets the text is
not even valid JSON, so it cannot be split. Atomicity is judged on the attribute's domain as the design uses it, so
1NF holds.

**`meter_network_id` against `meter_id`.** `sp_IngestTelemetryPacket` derives `meter_id` *from* the header's
`meter_network_id`, by looking it up in METER.

* $meter\_network\_id \not\rightarrow meter\_id$ (case C of slide 22-7). Counterexample: packets from an id that is
  not yet installed are stored UNMATCHED with `meter_id = NULL`; once the meter is installed, packets with the same
  id are MATCHED.
* $meter\_id \rightarrow meter\_network\_id$ agrees with today's data, because no procedure changes `METER.network_id`.
  But the column means *the id the device sent*, a snapshot, like the bill's debtor (§4.6). The schema does not
  forbid re-provisioning a meter's network id; a packet received before that must still show what it carried.

So the dependency is not placed in $F$, and the table is in BCNF.

`IX_TELEMETRY_PACKET_network (meter_network_id, received_at)` serves the search for unmatched packets, which have no
meter_id at all.

**Measured reason not to split the payload into a child table** (NF proof 5, a calculation). On the C1 data, 2,204
packets carry 7,567 OBIS values. A child table would store each value twice, once there and once in METER_READING,
and add a second insert to every packet. Ingestion p95 is 13.96 ms (C2). The C1 database already uses
**21.13 MB of the 27 MB** cap (`evidence/3NF-2026-11-30/local/23-v7-c1_large_set.txt`).

### 4.3 `TRANSFORMER_CURRENT_STATE` (BCNF)

**Keys.** {state_id} and {transformer_id, obis_code}. Every other attribute depends on the whole key, so the table
is in BCNF.

The sums are **derived** from METER_READING, i.e. redundancy *across* tables. The specification asks for exactly
this: §4.2 p.10 requires an intermediate table for the whole hierarchy, refreshed by an authorized user, and §IV
p.13 names it as a contention point.

**Measured.**

* NF proof 2A reads the state with **2** logical reads on TRANSFORMER_CURRENT_STATE. The live recursive roll-up (2B)
  needs a worktable of **404** reads, plus 120 on TRANSFORMER and 20 on METER. (2A returns 38 rows, 2B 8, see the
  caveat above.)
* The refresh of the whole tree is a batch job: 193.84 ms in C2, 41.17 ms (v6) and 53.84 ms (v7) locally on 30/11.
* `sp_GetTransformerState` p95 is 8.48 ms (C2).

### 4.4 `AGGREGATE` (BCNF)

**Keys.** {aggregate_id}, plus one unique key per owner kind, by meter or by transformer (filtered indexes, because
the owner columns are nullable). No other FD.

The totals are derived from readings, but only **until the readings are purged**. Detailed readings are kept 36
months, or 1 month after a GDPR request (§1.4 p.6–7). The aggregates are kept and are immutable (TR02). After a
purge they are the *only* copy of that history, so they are not redundant.

**Measured.**

* NF proof 3A reads **166** pages of AGGREGATE; 3B re-aggregates **346** pages of METER_READING. That is on a set
  where readings exist for just over a month.
* `sp_GetDayAheadAggregates` p95 is 37.31 ms and `sp_GetPremiseAggregates` p95 is 5.41 ms (C2).

### 4.5 `USER_ACCOUNT` (BCNF)

**Keys.** {user_id} and {email}. No other FD.

The role-specific columns are NULL for the roles that do not use them. That is a Guideline 3 trade-off, not an FD
violation. It is the single-relation mapping of a specialization with a type attribute (Elmasri & Navathe, EER
mapping step 8, option 8C; `role_code` is the type), agreed with the instructor on 09/11/2026 (create.sql header).

Every role-protected procedure checks its caller with `sp__AssertRole`, which reads this one table.

**Measured.** NF proof 4A reads **3** pages. The 4-table subtype split (4B) reads 3 + 62 + 63 + 63 = **191**, with
three joins. `sp_Login` p95 is 6.34 ms (C2).

### 4.6 `BILL` (BCNF)

**Keys.** {bill_id}. `(premise_id, period_start)` is unique only for bills that are not cancelled, so it is not a
candidate key.

The question is whether `user_id` and `supplier_org_id` are transitive copies through `premise_id`. They are not,
because the bill *records* the consumer and the supplier at the time it is issued (create.sql: "BILL keeps consumer
and supplier as they were when issued"). By slide 22-7:

* $premise\_id \not\rightarrow supplier\_org\_id$ in BILL. Counterexample: `sp_ChangeSupplier` changes the premise's
  supplier, after which the premise has bills from two suppliers.
* $premise\_id \not\rightarrow user\_id$ (the debtor) by the same reasoning. The debtor of an issued bill does not
  change if the premise is ever registered to another consumer, which the table and TR07 allow.

The same applies to the dates computed at issue (§3.7).

Unlike §3.4 and §3.5, the copies here *are* the record: an accounting document kept unchanged (§1.4 p.6 of the
specification; TR22 forbids deleting bills).

### 4.7 `NOTIFICATION` (BCNF)

**Keys.** {notification_id} and {event_id, channel}.

`recipient` is the address the message went to: the email or phone **at send time**. $user\_id \not\rightarrow
recipient$, with two counterexamples:

* `sp_UpdateMyProfile` changes the phone, and old notifications keep the number they were sent to;
* `sp_ExecuteGdprRequest` erases `recipient` (sets NULL) on the user's notifications while the user row stays.

`user_id` is likewise the addressee at send time.

`IX_NOTIFICATION_user (user_id, created_at)` serves `sp_ListMyNotifications` and the GDPR erasure. A derived
recipient could not do the erasure: the right to be forgotten must remove where the messages went while keeping the
fact that an alert was raised (tests.sql M6).

---

## 5. Verification evidence

### 5.1 Where it ran

| Environment | What |
|---|---|
| **Local** | SQL Server 2022 (16.0.4325) in Podman, fresh databases with the course settings: SIMPLE recovery, RCSI on, data cap 27 MB, log cap 20 MB. Output in `evidence/3NF-2026-11-30/local/`. |
| **SQL2025** | `mssql.cs.ucy.ac.cy\SQL2025`, database `ichara09` (the team's server since 25/11), by `evidence/3NF-2026-11-30/run_on_sql2025.sh`. Output in `evidence/3NF-2026-11-30/sql2025/`. |

The script first rebuilt the database with the v6 code (commit 568446b), so that both performance runs used the
same server and the same demo data. It then built v7, ran every test, and ended with a clean v7 build and the Lab 7
procedures. A read-only inventory checked that the lab tables of the same database were unchanged.

### 5.2 Correctness

| Check | Local | SQL2025 |
|---|---|---|
| `build_all.sql` run 1 (fresh) | exit 0, 0 `Msg`; 31 tables, 8 views, 8 + 2 functions, 24 triggers, **119** procedures, **16** indexes | exit 0, 0 `Msg`; 31 tables, 24 triggers, 121 procedures (119 + the 2 Lab 7 procedures of the same database), 16 indexes |
| `build_all.sql` run 2 (populated) | exit 0, 0 `Msg`, same counts, same row counts as run 1 | exit 0, 0 `Msg`, same counts; plus a third, final clean build |
| `tests.sql` | **99 tests, 0 not passed**: the 82 of v6 plus 17 in section N; re-run gives 99/99 | **99 tests, 0 not passed** |
| `tests.sql` on v6 (baseline, same day) | 82/82 | — |
| `sql/` telemetry and VEE tests | ingest 4, storage 8, VEE range 5, VEE delta 9 = **26/26**; vee_edit and spike_preview PASS | **26/26**; 2 of 2 PASS |
| `select.sql` (UC-01 … UC-20) | exit 0, 0 errors | exit 0, 0 errors |
| `select.sql`, v6 against v7 on fresh builds | identical output except the new last column of `sp_GetWorkOrderHistory` | — |
| Lab 7 procedures, v6 against v7 | same columns; the rows match, apart from the demo premise that the `sql/` seed scripts had added to the v7 test database | updated to v7, and both answer |
| Row counts after `import.sql`, v6 against v7 (same day) | identical for the 25 common tables | — |

### 5.3 Performance: `perf.sql` PART 1, 10,000 calls, before and after

**Local, C1 data set** (8 synthetic consumers × 2 days on top of import.sql, 14,093 readings): the same sequence on
a fresh v6 and a fresh v7 database. The timer of the Linux container steps in about 4 ms, so p50 and p95 fall on
its ticks (0 or about 4.1 ms). The **mean** is the comparable figure.

| Procedure | Calls | v6 mean | v7 mean | v6 p95 | v7 p95 | v6 max | v7 max | Failed (v6 / v7) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| **ALL** | 10,000 | 1.07 | **0.74** | 4.16 | 4.12 | 127.66 | 94.37 | 0 / 0 |
| sp_GetPremiseReadings | 3,000 | 1.58 | 0.54 | 4.18 | 4.11 | 24.69 | 65.74 | 0 / 0 |
| sp_GetPremiseAggregates | 1,000 | 0.47 | 0.35 | 4.11 | 4.10 | 127.66 | 4.27 | 0 / 0 |
| sp_ListMyWorkOrders | 1,000 | 0.38 | 0.34 | 4.10 | 4.10 | 16.58 | 24.78 | 0 / 0 |
| sp_IngestTelemetryPacket | 1,000 | 1.31 | 1.18 | 4.16 | 4.13 | 61.68 | 41.23 | 0 / 0 |
| sp_GetTransformerState | 1,000 | 0.80 | 0.91 | 4.14 | 4.13 | 4.26 | 4.30 | 0 / 0 |
| sp_Login | 1,000 | 0.50 | 0.49 | 4.13 | 4.11 | 8.40 | 4.20 | 0 / 0 |
| sp_GetDayAheadAggregates | 500 | 2.61 | 2.73 | 4.18 | 4.16 | 8.31 | 8.33 | 0 / 0 |
| sp_ListSupplierBills | 500 | 0.51 | 0.55 | 4.12 | 4.11 | 16.41 | 33.04 | 0 / 0 |
| sp_PayBill | 500 | 1.15 | 0.95 | 4.14 | 4.14 | 69.94 | 20.47 | 0 / 0 |
| sp_SubmitServiceRequest | 500 | 0.78 | 0.85 | 4.14 | 4.12 | 8.22 | 94.37 | 0 / 0 |

(ms; `evidence/3NF-2026-11-30/local/30-v6-perf_sql.txt`, `31-v7-perf_sql.txt`)

Every procedure meets p95 < 2,000 ms with 0 failed calls, before and after. The differences between v6 and v7 are
within run-to-run noise (single maxima of a few tens of ms come from plan compilation and the shared container).
The measured procedures that touch the changed tables show no regression:

* `sp_ListMyWorkOrders` reads `view_OPEN_WORK_ORDER`, now joined to POSTAL_AREA and MUNICIPALITY;
* `sp_GetTransformerState` counts critical events through EVENT_TYPE;
* `sp_SubmitServiceRequest` stores meter-only jobs;
* `sp_PayBill` stores no user_id.

As in C2, perf.sql calls the premise procedures as the DSO, so the consumer's `fn_CanViewReadings`, which now reads
HISTORICAL_ACCESS, is checked functionally (tests.sql D7, D8 and N8b), not timed.

**PART 3 (IX1, before and after)** is identical in v6 and v7: query A 124 → 6 and query B 347 → 9 logical reads.

**Reference, C2 (22/11).** On the 2022 server with the C1 set: p95 = 22.71 ms overall, 0 failed
(`evidence/C2/perf_results.md`). That run used another server and another day, so it is a reference point, not a
like-for-like baseline. The like-for-like comparisons are the local table above and the SQL2025 table below.

**SQL2025, demo data (import.sql, 7,550 readings of 12 meters), before (v6) and after (v7).** Same server, same
data, run minutes apart (`evidence/3NF-2026-11-30/sql2025/02-v6-perf_sql.txt`, `04-v7-perf_sql.txt`). Here the
timer has fine resolution, so p95 is meaningful.

| Procedure | Calls | v6 mean | v7 mean | v6 p95 | v7 p95 | v6 max | v7 max | Failed (v6 / v7) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| **ALL** | 10,000 | 13.21 | **12.89** | 35.77 | **35.95** | 206.55 | 175.94 | 0 / 0 |
| sp_GetPremiseReadings | 3,000 | 20.41 | 20.09 | 24.18 | 23.40 | 169.98 | 175.27 | 0 / 0 |
| sp_GetPremiseAggregates | 1,000 | 4.76 | 4.62 | 6.36 | 6.30 | 93.50 | 86.24 | 0 / 0 |
| sp_ListMyWorkOrders | 1,000 | 4.46 | 4.31 | 5.54 | 5.40 | 136.39 | 144.13 | 0 / 0 |
| sp_IngestTelemetryPacket | 1,000 | 14.76 | 14.00 | 16.54 | 16.02 | 119.94 | 109.68 | 0 / 0 |
| sp_GetTransformerState | 1,000 | 7.72 | 7.56 | 9.68 | 9.61 | 171.05 | 150.00 | 0 / 0 |
| sp_Login | 1,000 | 5.74 | 5.47 | 7.52 | 7.12 | 38.27 | 34.02 | 0 / 0 |
| sp_GetDayAheadAggregates | 500 | 41.61 | 41.23 | 49.93 | 48.46 | 206.55 | 175.94 | 0 / 0 |
| sp_ListSupplierBills | 500 | 5.58 | 5.56 | 6.98 | 6.87 | 90.76 | 85.93 | 0 / 0 |
| sp_PayBill | 500 | 10.73 | 10.01 | 12.39 | 11.74 | 91.12 | 74.98 | 0 / 0 |
| sp_SubmitServiceRequest | 500 | 8.95 | 8.46 | 10.71 | 10.19 | 87.44 | 68.01 | 0 / 0 |

The overall p95 is **35.77 ms before and 35.95 ms after**, 56 times under the 2,000 ms target, with 0 failed calls.
All ten procedures have a slightly lower p95 than with v6, by at most 1.5 ms; the overall p95 is 0.18 ms higher.
**There is no regression.**

* The transformer-tree refresh (a batch job) took 280.78 ms with v6 and 146.68 ms with v7, i.e. noise of a shared
  server.
* PART 3 (IX1) is identical in both: query A 90 → 4 and query B 211 → 10 logical reads.
* These numbers are on the demo data that fits next to the lab tables under the 27 MB cap. The large C1 comparison
  is the local table above.

### 5.4 Bulk load (`bulk_import.sql` and `data/*.dat`)

The `.dat` files had the v6 layout, and there were none for NOTIFICATION or the six new tables. All **31** tables
were exported with `bcp -w -k -E` from a fresh v7 build with the import.sql data
(`evidence/3NF-2026-11-30/local/42-bcp-export.txt`). They were then loaded with `bulk_import.sql` into an empty v7
database, built without import (`43-bulk_import.txt`).

Row counts and `CHECKSUM_AGG(BINARY_CHECKSUM(*))` are **identical for all 31 tables** (`44-`, `45-checksum-*.txt`).

This could only be run locally. The course login has no bulk-load permission (see the bulk_import.sql header).

### 5.5 SQL2025 run (30/11/2026, 16:02–16:13)

Code under test: commit `9901425` on `ioannis/3nf-normalization`; v6 baseline `568446b`
(`evidence/3NF-2026-11-30/sql2025/run_log.txt`).

| Step | Result |
|---|---|
| guard and lab inventory before | `ntheva\SQL2025 / ichara09`. The lab tables (25 tables, 21 FKs) are identical to the 25/11 inventory. Data 20.44 MB, Query Store OFF |
| v6 build + perf.sql | OK; 10,000 calls, p95 35.77 ms, 0 failed |
| v7 build 1 + perf.sql | OK, 31 tables; 10,000 calls, p95 35.95 ms, 0 failed; data 21.13 MB |
| v7 build 2 | OK, same counts |
| tests.sql | 99 tests, 0 not passed |
| sql/ tests | 26/26, plus vee_edit and spike_preview PASS |
| select.sql | OK, UC-01 … UC-20, 0 errors |
| NF proof | OK (`21-NF_proof_output.txt`) |
| final build | OK; the database holds the import.sql demo data, 20.56 MB of 27 MB |
| Lab 7 procedures | `sp_PremisesByDistrict` updated to v7 and answers (6 premises in Λευκωσία); `sp_MeterStatusSummary` answers |
| lab inventory after | identical; Query Store OFF |

No output file of the run contains an error message (`Msg`).

**NF proof on SQL2025 (demo data).** The timer resolution is fine here, and the pairs 1A–1C, 3A/3B and 4A/4B return
the same rows on both sides.

| Variant | Elapsed ms | Logical reads |
|---|---:|---|
| 1A / 1B / 1C | 65.5 / 69.1 / 114.6 | 10 / 211 / 10 + 48 + worktable 731 |
| 2A / 2B (34 / 24 rows) | 22.2 / 98.0 | 2 (+68 TRANSFORMER) / worktable 430 + 114 + 30 + 4 |
| 3A / 3B (30 rows each) | 29.3 / 60.0 | 62 / 211 |
| 4A / 4B (23 rows each) | 14.3 / 32.8 | 3 / 2 + 47 + 47 + 47 |

### 5.6 Limits and open points

* **Timers.** Local times have a resolution of about 4 ms, so means and logical reads are the comparable figures.
  The NF proof's elapsed times are near zero on this data size.
* **Concurrency.** Parallel ingestion was not load-tested, in v6 or v7. The contention arguments of §4.1 and §4.2
  are reasoning from `contention_D8.md`, not measurements.
* **Two kept dependencies.** `EVENT` and `TRANSFORMER` each keep one documented dependency (§3.7).
* **Correcting a postal area.** Once a postal code is stored, its parish and municipality are those of the first
  premise that used it. A later premise that spells them differently gets 50004, and no procedure corrects the area
  itself. An officer's `UPDATE POSTAL_AREA` (or a future procedure) fixes it once for every premise; that is the
  intended effect of 3NF, but there is no screen for it yet.
* **Stale documents.** These still describe v6 and need updating: `docx/src/data_dictionary.md`, the ER diagram
  `MDMS_Cy_ERD_v7.erdplus` (despite its name, it predates schema v7) and `MDMS_Cy_SQL_Build_Spec.md`.
* **The other course instance.** The SQL Server 2022 instance `mssql.cs.ucy.ac.cy` still holds the v6 build of
  22/11; it was not touched.
