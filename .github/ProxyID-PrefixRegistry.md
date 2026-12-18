# Proxy-ID Prefix Registry — SOL_MAIN Database

> **AUTHORITATIVE DOCUMENT**: This file is the single source of truth for all registered Proxy-ID prefixes in the SOL_MAIN database. Every prefix used in any `*Types` table must be registered here before the type row is seeded. Copilot must read this file when creating new entity types or Proxy-enabled tables.

---

## Format Reference

A Proxy-ID takes the form:

```
{Prefix}:{PartKey}:{GUID}
```

| Segment | Type | Length | Example |
|---------|------|--------|---------|
| `Prefix` | Uppercase alphanumeric | 4 chars | `MSTR` |
| `PartKey` | Hex-encoded year+month | 5 chars | `316BD` |
| `GUID` | `NEWID()` as string | 36 chars | `E2CDF52E-D5CA-468D-A2F4-D8892DAC0EB8` |

**Full example:** `MSTR:316BD:E2CDF52E-D5CA-468D-A2F4-D8892DAC0EB8`

---

## Prefix Naming Rules

1. **Exactly 4 characters** — uppercase letters (A–Z) and digits (0–9) only. No hyphens, underscores, or spaces.
2. **Globally unique** — no two rows in any `*Types` table anywhere in the database may share the same prefix. Check this registry before registering a new prefix.
3. **Semantically meaningful** — abbreviate the entity subtype name, not the schema name. A developer reading the proxy should be able to guess the entity type from the prefix alone.
4. **Schema-namespaced guidance** — the first two characters *should* loosely reflect the schema domain (see table below) to help with collision avoidance and readability. This is a strong recommendation, not a hard constraint.
5. **Immutable once seeded** — after a prefix is seeded into a type table in any deployed environment, it cannot be changed. It becomes part of every proxy string ever generated for that type.

### Schema Namespace Guidance

| Schema | Recommended Prefix Start | Domain |
|--------|--------------------------|--------|
| `ACC` | `AC**` | Account, Dealer, Tenant management |
| `ACE` | `CE**` | Customer-facing entities (CRM) |
| `AFL` | `AF**` | Affiliate marketing |
| `AUD` | `AU**` | Audit records |
| `CME` | `CM**` | Commission & compensation |
| `DOC` | `DO**` | Document management |
| `FNE` | `FN**` | Financing & funding |
| `MAC` | `MA**` | Master catalog (Estimates, Quotes, POs) |
| `MAS` | `MS**` | Monitoring & alarm systems |
| `MSG` | `MG**` | Messaging: SMS and email conversations |
| `INE` | `IN**` | Inventory engine |
| `QAL` | `QL**` | Qualified leads |
| `RSU` | `RS**` | Resource & user management |
| `WRK` | `WK**` | Workforce: installers, sales reps, pay |
| `SEC` | `SC**` | Security & access control |

> **Note on legacy prefixes:** Prefixes registered before this convention was established (`MSTR`, `QUAD`) are grandfathered and do not follow the namespace guidance. All new registrations must follow these rules.

---

## Registered Prefixes

### ACC — Account & Tenant Management

| Prefix | TypeId | TypeName | Type Table | Description | Registered |
|--------|--------|----------|------------|-------------|------------|
| `MSTR` | 1 | Master Tenant | `ACC.DealerTenantTypes` | The master/root dealer tenant | 2026-03-13 |
| `QUAD` | 2 | Quadradia Tenant | `ACC.DealerTenantTypes` | Quadradia dealer tenant | 2026-03-13 |
| `SOLA` | 3 | Lighting Company Tenant | `ACC.DealerTenantTypes` | Lighting company with sales reps and technicians | 2026-05-09 |
| `CIMT` | 4 | Manufacturing Company Tenant | `ACC.DealerTenantTypes` | Manufacturing company tenant | 2026-10-26 |

### AFL — Affiliate Marketing

> **`AFL.AffiliateTypes` IDs are not fixed.** Migration `20260505_1200` seeded them with `MERGE`
> without explicit IDs, so each environment numbered them in its own order (SOL_MAIN dev:
> `AFIN`=1, `AFPR`=2, `AFST`=3). Look these types up by `Prefix`, never by ID. Newer AFL type
> tables below are seeded with explicit IDs, which are stable.

| Prefix | TypeId | TypeName | Type Table | Description | Registered |
|--------|--------|----------|------------|-------------|------------|
| `AFIN` | 1 (dev; varies) | Influencer Affiliate | `AFL.AffiliateTypes` | Social media influencer affiliate | 2026-05-05 |
| `AFPR` | 2 (dev; varies) | Partner Affiliate | `AFL.AffiliateTypes` | Business partner affiliate | 2026-05-05 |
| `AFST` | 3 (dev; varies) | Standard Affiliate | `AFL.AffiliateTypes` | General-purpose affiliate account | 2026-05-05 |
| `AFAW` | 1 | Website Application | `AFL.AffiliateApplicationTypes` | Affiliate signup from the public website form | 2026-11-03 |
| `AFBP` | 1 | Post Reward | `AFL.BucksTransactionTypes` | Bucks credit for an approved social media post | 2026-11-03 |
| `AFBR` | 2 | Referral Reward | `AFL.BucksTransactionTypes` | Bucks credit for a qualifying referred purchase | 2026-11-03 |
| `AFBD` | 3 | Redemption | `AFL.BucksTransactionTypes` | Bucks debit applied to an order | 2026-11-03 |
| `AFBA` | 4 | Adjustment | `AFL.BucksTransactionTypes` | Manual staff Bucks correction (credit or debit) | 2026-11-03 |

### DOC — Document Management

| Prefix | TypeId | TypeName | Type Table | Description | Registered |
|--------|--------|----------|------------|-------------|------------|
| `DOCT` | 1 | General Document | `DOC.DocumentTypes` | General-purpose uploaded document, including contracts and engineering files | 2026-10-24 |

### ACT — Activities

| Prefix | TypeId | TypeName | Type Table | Description | Registered |
|--------|--------|----------|------------|-------------|------------|
| `ATTK` | — | Task | *(none; `ACT.StaffTasks.Proxy`)* | A staff task (call, follow-up, install) tied to a lead, customer, quote or invoice | 2026-12-17 |

### ACE — Customer Entities

| Prefix | TypeId | TypeName | Type Table | Description | Registered |
|--------|--------|----------|------------|-------------|------------|
| `CEAP` | — | Appointment | *(none; `ACE.Appointments.Proxy`)* | A calendar appointment with a lead, customer or contact | 2026-11-23 |

### MAC — Master Catalog

| Prefix | TypeId | TypeName | Type Table | Description | Registered |
|--------|--------|----------|------------|-------------|------------|
| `MAMS` | — | Roofline Measurement | *(none; `MAC.Measurements.Proxy`)* | A lead's roofline measurement from a KML file | 2026-11-17 |
| `MAQT` | seeded | Lead quote | `MAC.QuoteTypes` | A quote for one product made for a lead (`MAC.Quotes.Proxy`) | 2026-11-17 |
| `MAQS` | — | Quote signature link | *(none; `MAC.QuoteSignatures.Proxy`)* | An e-signature link emailed for a quote, and its signature once signed | 2026-11-17 |
| `MAIV` | — | Customer invoice | *(none; `MAC.Invoices.Proxy`)* | A bill to a lead or customer, usually made from a signed quote | 2026-11-20 |
| `MAPY` | — | Customer payment | *(none; `MAC.Payments.Proxy`)* | Money received from a customer, applied to one or more invoices | 2026-11-20 |
| `MAPE` | — | Public estimate | *(none; `MAC.PublicEstimates.Proxy`)* | A price range the public AI quoting MCP server gave | 2026-11-21 |

### MCH — Merchant Services

| Prefix | TypeId | TypeName | Type Table | Description | Registered |
|--------|--------|----------|------------|-------------|------------|
| `MCTR` | — | Card or ACH transaction | *(none; `MCH.TransactionRequests.Proxy`)* | A card or ACH sale, refund or void sent to a payment gateway | 2026-11-20 |

### MSG — Messaging

| Prefix | TypeId | TypeName | Type Table | Description | Registered |
|--------|--------|----------|------------|-------------|------------|
| `MGCV` | — | Conversation | *(none; `MSG.Conversations.Proxy`)* | One SMS and email thread with a lead, customer or unknown sender | 2026-11-18 |
| `MGMS` | — | Message | *(none; `MSG.Messages.Proxy`)* | One SMS, MMS or email in or out | 2026-11-18 |
| `MGCL` | — | Call | *(none; `MSG.Calls.Proxy`)* | One recorded phone call placed from the admin app | 2026-11-20 |

### RSU — Resource & Users

| Prefix | TypeId | TypeName | Type Table | Description | Registered |
|--------|--------|----------|------------|-------------|------------|
| *(none yet — reserved namespace `RS**`)* | | | | | |

### QAL — Qualified Leads

| Prefix | TypeId | TypeName | Type Table | Description | Registered |
|--------|--------|----------|------------|-------------|------------|
| `QLBD` | — | Builder | *(none; `QAL.Builders.Proxy`)* | A home builder in the new-construction builder program | 2026-12-09 |
| `QLBP` | — | Builder plan | *(none; `QAL.BuilderPlans.Proxy`)* | A builder's floor plan with its drawing set and template measurement | 2026-12-09 |

### WRK — Workforce

| Prefix | TypeId | TypeName | Type Table | Description | Registered |
|--------|--------|----------|------------|-------------|------------|
| `WKTM` | — | Team member | *(none; `WRK.TeamMembers.Proxy`)* | An installer, helper or sales rep (employee or 1099 contractor) | 2026-12-18 |
| `WKAT` | — | Agreement template | *(none; `WRK.AgreementTemplates.Proxy`)* | A kind of pay contract offered (per foot, per job, hourly, commission) | 2026-12-18 |
| `WKAG` | — | Agreement | *(none; `WRK.Agreements.Proxy`)* | A pay contract a team member signed | 2026-12-18 |
| `WKJB` | — | Install job | *(none; `WRK.InstallJobs.Proxy`)* | The install work for a sold lead, one per phase | 2026-12-18 |
| `WKWL` | — | Work log | *(none; `WRK.WorkLogs.Proxy`)* | One day of one person's work on an install job | 2026-12-18 |
| `WKEX` | — | Job expense | *(none; `WRK.InstallJobExpenses.Proxy`)* | A rental, tool or subcontractor cost on an install job | 2026-12-18 |
| `WKER` | — | Earning | *(none; `WRK.Earnings.Proxy`)* | One line of installer pay, commission, bonus or chargeback | 2026-12-18 |
| `WKPO` | — | Payout | *(none; `WRK.Payouts.Proxy`)* | A payment to a team member | 2026-12-18 |

---

## How to Add a New Prefix

Follow this process every time a new entity type is introduced:

### Step 1 — Claim the prefix here
Add a row to the appropriate schema table above **before** writing any SQL. If no suitable schema section exists, add one. Verify the 4-character code does not already appear anywhere in this file.

### Step 2 — Add `Prefix VARCHAR(4) NOT NULL` to the `*Types` table
Type tables hold the prefix definition. Entity tables consume it. Never put `Prefix` directly on an entity table.

```sql
-- In the *Types table DDL:
[Prefix] [varchar](4) NOT NULL,
CONSTRAINT [UQ_MyEntityTypes_Prefix] UNIQUE ([Prefix])
```

### Step 3 — Seed the prefix value in a data migration
```sql
-- In the data migration:
MERGE INTO [schema].[MyEntityTypes] AS target
USING (VALUES (1, 'AFLT', 'Standard Affiliate', '...')) 
      AS source ([Id], [Prefix], [Name], [Description])
ON target.[Id] = source.[Id]
WHEN MATCHED THEN UPDATE SET target.[Prefix] = source.[Prefix], target.[Name] = source.[Name]
WHEN NOT MATCHED THEN INSERT ([Prefix], [Name], [Description]) VALUES (source.[Prefix], source.[Name], source.[Description]);
```

### Step 4 — Register in `MAC.vwTableTypesAndPrefixes`
Add a `UNION` block to [Views/MAC/vwTableTypesAndPrefixes.sql](../Views/MAC/vwTableTypesAndPrefixes.sql):

```sql
UNION
SELECT
    [MyEntityTypeID]          AS [Id]
    , [Prefix]
    , [Name]
    , [Description]
    , 'AFL'                   AS [Schema]
    , 'MyEntityTypes'         AS [TableName]
    , 'MyEntity'              AS [TypeName]
FROM [AFL].[MyEntityTypes]
WHERE (IsDeleted = 0)
```

### Step 5 — Add branch to `MAC.fxGeneratePrefixParts`
Add an `ELSE IF` block to [Functions/MAC/fxGeneratePrefixParts.sql](../Functions/MAC/fxGeneratePrefixParts.sql):

```sql
ELSE IF (@TypeName = 'MyEntity')
BEGIN
    SELECT @Prefix = Prefix FROM [AFL].[MyEntityTypes] AS T WITH (NOLOCK)
    WHERE (T.MyEntityTypeID = @TypeId);
END
```

### Step 6 — Add `Proxy` and `PartKey` columns to the entity table
```sql
[MyEntityTypeId] [int]          NOT NULL,  -- FK to *Types table
[Proxy]          [varchar](100) NOT NULL,
[PartKey]        [varchar](6)   NOT NULL,
```

### Step 7 — Generate the proxy in INSERT stored procedures
```sql
DECLARE @Proxy VARCHAR(100) = (
    SELECT [MAC].[fxGeneratePrefixProxy]('MyEntity', @MyEntityTypeId)
) + CAST(NEWID() AS NVARCHAR(36));
-- Store both Proxy and the PartKey segment
DECLARE @PartKey VARCHAR(6) = LEFT(PARSENAME(REPLACE(@Proxy, ':', '.'), 2), 6);
```

---

## Infrastructure Objects

These objects must exist before any entity can use the Proxy-ID pattern:

| Object | Schema | Type | File | Purpose |
|--------|--------|------|------|---------|
| `fxGetPartKey` | `UTL` | Scalar Function | `Functions/UTL/fxGetPartKey.sql` | Returns hex year+month PartKey |
| `vwTableTypesAndPrefixes` | `MAC` | View | `Views/MAC/vwTableTypesAndPrefixes.sql` | Central prefix registry view |
| `fxGeneratePrefixParts` | `MAC` | TVF | `Functions/MAC/fxGeneratePrefixParts.sql` | Returns (Prefix, PartKey) for a TypeName+TypeId |
| `fxGeneratePrefixProxy` | `MAC` | Scalar Function | `Functions/MAC/fxGeneratePrefixProxy.sql` | Returns `Prefix:PartKey:` prefix string |
| `fxGetPrefixTypeIdFromProxy` | `MAC` | TVF | `Functions/MAC/fxGetPrefixTypeIdFromProxy.sql` | Parses a proxy back to its components |

**Status:** All five objects are pending creation in Phase 1 (Migration `20260505_1000_AddProxyIdFoundation`).

---

## Column Standards

| Column | Type | Nullable | Constraint | Notes |
|--------|------|----------|------------|-------|
| `Prefix` (on `*Types` tables) | `VARCHAR(4)` | NOT NULL | `UQ_*Types_Prefix` | Source of truth for prefix code |
| `Proxy` (on entity tables) | `VARCHAR(100)` | NOT NULL | `UQ_*_Proxy` | Full `Prefix:PartKey:GUID` string |
| `PartKey` (on entity tables) | `VARCHAR(6)` | NOT NULL | — | Duplicate of middle segment; enables indexed filtering |

> **PartKey must be VARCHAR(6), not INT.** The hex value (e.g., `316BD`) cannot be stored as an integer.

---

## Anti-Patterns (Never Do These)

❌ Do not put a `Proxy` or `PartKey` column on a `*Types` table — type tables define prefixes, not proxies  
❌ Do not store `PartKey` as `INT` — it is a hex string  
❌ Do not hardcode prefix strings in stored procedures — always call `MAC.fxGeneratePrefixProxy`  
❌ Do not reuse a prefix code across different entity types  
❌ Do not register a prefix without adding it to this file first  
❌ Do not change a prefix that has already been seeded in any deployed environment  
