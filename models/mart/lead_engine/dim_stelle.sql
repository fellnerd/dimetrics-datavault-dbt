{#
    Mart: dim_stelle
    Grain: 1 Zeile je Stelle und Quelle (hub_stelle) + Unbekannt-Zeile (-1). SCD1 (aktueller Stand).
           Stern, kein Snowflake: die Firma steht nur als Attribut (firma_code/firma_name) in der Dimension,
           der firma_key gehoert in die Fakten.
    Quellen: hub_stelle, link_stelle_firma (juengste Zuordnung), hub_firma,
             sat_stelle__karriere, sat_stelle__theirstack, sat_stelle__website, sat_stelle__freelancer, sat_stelle__adzuna, sat_stelle__ted,
             sat_stelle__freelancermap, sat_stelle__vergabe,
             sat_stelle__hays, sat_stelle__stepstone, sat_stelle__derstandard (jeweils aktueller Stand)
#}
{{ config(materialized='table', as_columnstore=false, tags=['dimension']) }}

WITH link_aktuell AS (
    SELECT hk_stelle, hk_firma
    FROM (
        SELECT l.hk_stelle, l.hk_firma,
               ROW_NUMBER() OVER (PARTITION BY l.hk_stelle ORDER BY l.dss_load_date DESC, l.hk_firma) AS rn
        FROM {{ ref('link_stelle_firma') }} l
    ) x
    WHERE rn = 1
),

firma_name AS (
    SELECT f.hk_firma, f.collision_code, f.firma_bk,
           COALESCE(k.company_name, t.company_name, fp.firma_name, ad.firma_name, wf.firma_name, ffm.firma_name, fvg.firma_name, fhy.firma_name, fss.firma_name, fds.firma_name) AS firma_name_quelle,
           CASE f.collision_code WHEN 'karriere' THEN k.company_slug
                                 WHEN 'theirstack' THEN t.company_domain END        AS firma_code_quelle
    FROM {{ ref('hub_firma') }} f
    LEFT JOIN {{ ref('sat_firma__karriere') }} k
        ON k.hk_firma = f.hk_firma AND k.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__theirstack') }} t
        ON t.hk_firma = f.hk_firma AND t.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__firmenprofil') }} fp
        ON fp.hk_firma = f.hk_firma AND fp.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__adzuna') }} ad
        ON ad.hk_firma = f.hk_firma AND ad.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__website') }} wf
        ON wf.hk_firma = f.hk_firma AND wf.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__freelancermap') }} ffm
        ON ffm.hk_firma = f.hk_firma AND ffm.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__vergabe') }} fvg
        ON fvg.hk_firma = f.hk_firma AND fvg.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__hays') }} fhy
        ON fhy.hk_firma = f.hk_firma AND fhy.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__stepstone') }} fss
        ON fss.hk_firma = f.hk_firma AND fss.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__derstandard') }} fds
        ON fds.hk_firma = f.hk_firma AND fds.dss_is_current = 'Y'
),

basis AS (
    SELECT
        {{ surrogate_key("CONCAT_WS('||', h.collision_code, h.stelle_bk)") }} AS stelle_key,
        CAST(h.stelle_bk AS NVARCHAR(255))                                    AS stelle_id,
        CAST(COALESCE(k.title, t.title, w.title, fl.title, az.title, te.titel, fm.titel, vg.titel, hy.titel, ss.titel, ds.titel) AS NVARCHAR(500))            AS stelle_name_quelle,
        h.collision_code                                                      AS quelle_code,
        {{ lead_engine_quelle_name('h.collision_code') }}                     AS quelle_name,
        CAST(COALESCE(k.link, t.url, w.url, fl.url, az.url, te.url, fm.url, vg.url, vg.unterlagen_url, hy.url, ss.url, ds.url) AS NVARCHAR(1000))                AS url,
        CAST(COALESCE(k.locations, t.location, fl.location, az.location_name, te.buyer_city, fm.ort, vg.firma_ort, vg.auftraggeber_ort, hy.ort, ss.ort, ds.ort) AS NVARCHAR(500))              AS ort,
        CAST(COALESCE(k.employment_types, az.contract_type, fm.vertragsart, CASE WHEN vg.art = 'ausschreibung' THEN 'projekt' END, hy.vertragsart, ss.vertragsart, ds.vertragsart) AS NVARCHAR(255))                             AS beschaeftigungsart,
        CAST(COALESCE(k.salary, fl.budget, fm.budget,
             CASE WHEN ds.gehalt_min > 0 THEN CONCAT(N'ab ', FORMAT(ds.gehalt_min, 'N0', 'de-DE'), N' EUR', CASE ds.gehalt_intervall WHEN 'YEARLY' THEN N' jährlich' WHEN 'MONTHLY' THEN N' monatlich' END) END,
             CASE WHEN az.salary_min IS NOT NULL THEN CONCAT(CAST(CAST(az.salary_min AS INT) AS NVARCHAR(20)), ' - ', CAST(CAST(az.salary_max AS INT) AS NVARCHAR(20)), CASE WHEN az.salary_is_predicted = '1' THEN N' (geschaetzt)' ELSE N'' END) END) AS NVARCHAR(255))                  AS gehalt,
        CAST(t.seniority AS NVARCHAR(100))                                    AS seniority,
        CAST(COALESCE(k.is_home_office, t.is_remote, CASE WHEN fm.remote_prozent IS NOT NULL THEN CASE WHEN fm.remote_prozent >= 100 THEN 1 ELSE 0 END ELSE fm.ist_remote END,
             hy.ist_remote, CASE WHEN ss.homeoffice IS NOT NULL OR ss.ist_remote = 1 THEN 1 END, ds.ist_homeoffice) AS INT)                  AS ist_homeoffice,
        CAST(COALESCE(k.posted_date, t.date_posted, fl.veroeffentlicht_am, az.created_am, te.publication_date, fm.veroeffentlicht_am, vg.veroeffentlicht_am, hy.veroeffentlicht_am, ss.veroeffentlicht_am, ds.veroeffentlicht_am) AS DATE)                  AS veroeffentlicht_am,
        CAST(t.closed_at AS DATE)                                             AS geschlossen_am,
        CASE WHEN k.hk_stelle IS NOT NULL THEN CAST(k.is_active AS INT)
             WHEN t.hk_stelle IS NOT NULL THEN CASE WHEN t.closed_at IS NULL THEN 1 ELSE 0 END
             WHEN fl.hk_stelle IS NOT NULL THEN CASE WHEN fl.status = 'Offen' THEN 1 ELSE 0 END
             WHEN te.hk_stelle IS NOT NULL THEN CASE WHEN te.deadline_date IS NULL OR te.deadline_date >= CAST(GETDATE() AS DATE) THEN 1 ELSE 0 END
             WHEN fm.hk_stelle IS NOT NULL THEN CASE WHEN fm.ablauf_am IS NULL OR fm.ablauf_am >= CAST(GETDATE() AS DATE) THEN 1 ELSE 0 END
             WHEN vg.hk_stelle IS NOT NULL THEN CASE WHEN vg.art = 'ausschreibung' AND (vg.abgabefrist IS NULL OR vg.abgabefrist >= CAST(GETDATE() AS DATE)) THEN 1 ELSE 0 END
             WHEN ss.hk_stelle IS NOT NULL THEN CASE WHEN ss.ablauf_am IS NULL OR ss.ablauf_am >= CAST(GETDATE() AS DATE) THEN 1 ELSE 0 END
             WHEN ds.hk_stelle IS NOT NULL THEN CASE WHEN ds.ablauf_am IS NULL OR ds.ablauf_am >= CAST(GETDATE() AS DATE) THEN 1 ELSE 0 END
             ELSE 1 END                                                       AS ist_aktiv,
        CASE WHEN fn.firma_bk = '-1' THEN NULL
             ELSE ISNULL(fn.firma_code_quelle, CAST(fn.firma_bk AS NVARCHAR(255))) END AS firma_code,
        CASE WHEN fn.firma_bk = '-1' THEN NULL
             ELSE ISNULL(fn.firma_name_quelle, ISNULL(fn.firma_code_quelle, N'UNKNOWN')) END AS firma_name,
        COALESCE(k.dss_load_date, t.dss_load_date, w.dss_load_date, fl.dss_load_date, az.dss_load_date, te.dss_load_date, fm.dss_load_date, vg.dss_load_date, hy.dss_load_date, ss.dss_load_date, ds.dss_load_date, h.dss_load_date) AS dss_load_date,
        COALESCE(k.dss_record_source, t.dss_record_source, w.dss_record_source, fl.dss_record_source, az.dss_record_source, te.dss_record_source, fm.dss_record_source, vg.dss_record_source, hy.dss_record_source, ss.dss_record_source, ds.dss_record_source, h.dss_record_source) AS dss_record_source
    FROM {{ ref('hub_stelle') }} h
    LEFT JOIN {{ ref('sat_stelle__karriere') }} k
        ON k.hk_stelle = h.hk_stelle AND k.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_stelle__theirstack') }} t
        ON t.hk_stelle = h.hk_stelle AND t.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_stelle__website') }} w
        ON w.hk_stelle = h.hk_stelle AND w.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_stelle__freelancer') }} fl
        ON fl.hk_stelle = h.hk_stelle AND fl.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_stelle__adzuna') }} az
        ON az.hk_stelle = h.hk_stelle AND az.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_stelle__ted') }} te
        ON te.hk_stelle = h.hk_stelle AND te.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_stelle__freelancermap') }} fm
        ON fm.hk_stelle = h.hk_stelle AND fm.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_stelle__vergabe') }} vg
        ON vg.hk_stelle = h.hk_stelle AND vg.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_stelle__hays') }} hy
        ON hy.hk_stelle = h.hk_stelle AND hy.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_stelle__stepstone') }} ss
        ON ss.hk_stelle = h.hk_stelle AND ss.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_stelle__derstandard') }} ds
        ON ds.hk_stelle = h.hk_stelle AND ds.dss_is_current = 'Y'
    LEFT JOIN link_aktuell la ON la.hk_stelle = h.hk_stelle
    LEFT JOIN firma_name fn ON fn.hk_firma = la.hk_firma
)
SELECT
    stelle_key,
    stelle_id,
    stelle_id                                                                 AS stelle_code,
    ISNULL(stelle_name_quelle, N'UNKNOWN')                                    AS stelle_name,
    quelle_code,
    quelle_name,
    firma_code,
    firma_name,
    url,
    ort,
    beschaeftigungsart,
    gehalt,
    seniority,
    ist_homeoffice,
    veroeffentlicht_am,
    geschlossen_am,
    ist_aktiv,
    dss_load_date,
    dss_record_source
FROM basis
UNION ALL
SELECT CAST(-1 AS BIGINT), N'-1', N'-1', N'Unbekannt', N'-1', N'Unbekannt', NULL, NULL,
       NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL,
       CAST('1900-01-01' AS DATETIME2), N'SYSTEM'
