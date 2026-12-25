{#
    Mart: dim_firma
    Grain: 1 Zeile je Firma und Quelle (hub_firma) + Unbekannt-Zeile (-1). SCD1.
           Dieselbe Firma aus mehreren Quellen bleibt getrennt, bis ein Same-as-Link im Business Vault existiert.
           Firmen mit firma_bk '-1' (anonym/unbekannt) entfallen: Fakten verweisen dafuer auf -1.
    Quellen: hub_firma, sat_firma__karriere, sat_firma__theirstack, sat_firma__firmenprofil, sat_firma__adzuna, sat_firma__website, sat_firma__firmenbuch,
             sat_firma__freelancermap, sat_firma__vergabe,
             sat_firma__hays, sat_firma__stepstone, sat_firma__derstandard (jeweils aktueller Stand)
#}
{{ config(materialized='table', as_columnstore=false, tags=['dimension']) }}

WITH basis AS (
    SELECT
        {{ surrogate_key("CONCAT_WS('||', h.collision_code, h.firma_bk)") }} AS firma_key,
        CAST(h.firma_bk AS NVARCHAR(255))                                    AS firma_id,
        CAST(CASE h.collision_code
                 WHEN 'karriere'   THEN k.company_slug
                 WHEN 'theirstack' THEN t.company_domain
             END AS NVARCHAR(255))                                           AS firma_code_quelle,
        CAST(COALESCE(k.company_name, t.company_name, fp.firma_name, ad.firma_name, wf.firma_name, ffm.firma_name, fvg.firma_name, fhy.firma_name, fss.firma_name, fds.firma_name) AS NVARCHAR(255)) AS firma_name_quelle,
        h.collision_code                                                     AS quelle_code,
        {{ lead_engine_quelle_name('h.collision_code') }}                    AS quelle_name,
        CAST(COALESCE(k.company_size, t.employee_count_range) AS NVARCHAR(255)) AS groesse_klasse,
        CAST(t.employee_count AS INT)                                        AS mitarbeiter_anzahl,
        CAST(COALESCE(k.company_main_location, fvg.firma_ort) AS NVARCHAR(255))       AS hauptsitz,
        CAST(t.industry AS NVARCHAR(255))                                    AS branche,
        CAST(t.company_domain AS NVARCHAR(255))                              AS domain,
        CAST(COALESCE(fb.fn, fvg.firmenbuchnummer) AS NVARCHAR(30))                       AS fn,
        CAST(fb.sitz AS NVARCHAR(255))                                       AS firmenbuch_sitz,
        CAST(fb.rechtsform AS NVARCHAR(255))                                 AS rechtsform,
        CAST(fp.profil_url AS NVARCHAR(1000))                                AS profil_url,
        CAST(fp.website_url AS NVARCHAR(1000))                               AS website,
        CAST(COALESCE(t.is_recruiting_agency, fhy.ist_vermittler) AS INT)                                  AS ist_vermittler,
        COALESCE(k.dss_load_date, t.dss_load_date, fp.dss_load_date, ad.dss_load_date, wf.dss_load_date, ffm.dss_load_date, fvg.dss_load_date, fhy.dss_load_date, fss.dss_load_date, fds.dss_load_date, h.dss_load_date)          AS dss_load_date,
        COALESCE(k.dss_record_source, t.dss_record_source, fp.dss_record_source, ad.dss_record_source, wf.dss_record_source, ffm.dss_record_source, fvg.dss_record_source, fhy.dss_record_source, fss.dss_record_source, fds.dss_record_source, h.dss_record_source) AS dss_record_source
    FROM {{ ref('hub_firma') }} h
    LEFT JOIN {{ ref('sat_firma__karriere') }} k
        ON k.hk_firma = h.hk_firma AND k.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__theirstack') }} t
        ON t.hk_firma = h.hk_firma AND t.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__firmenprofil') }} fp
        ON fp.hk_firma = h.hk_firma AND fp.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__adzuna') }} ad
        ON ad.hk_firma = h.hk_firma AND ad.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__website') }} wf
        ON wf.hk_firma = h.hk_firma AND wf.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__firmenbuch') }} fb
        ON fb.hk_firma = h.hk_firma AND fb.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__freelancermap') }} ffm
        ON ffm.hk_firma = h.hk_firma AND ffm.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__vergabe') }} fvg
        ON fvg.hk_firma = h.hk_firma AND fvg.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__hays') }} fhy
        ON fhy.hk_firma = h.hk_firma AND fhy.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__stepstone') }} fss
        ON fss.hk_firma = h.hk_firma AND fss.dss_is_current = 'Y'
    LEFT JOIN {{ ref('sat_firma__derstandard') }} fds
        ON fds.hk_firma = h.hk_firma AND fds.dss_is_current = 'Y'
    WHERE h.firma_bk <> '-1'
)
SELECT
    firma_key,
    firma_id,
    ISNULL(firma_code_quelle, firma_id)                                      AS firma_code,
    ISNULL(firma_name_quelle, ISNULL(firma_code_quelle, N'UNKNOWN'))         AS firma_name,
    quelle_code,
    quelle_name,
    groesse_klasse,
    mitarbeiter_anzahl,
    hauptsitz,
    branche,
    domain,
    fn,
    firmenbuch_sitz,
    rechtsform,
    profil_url,
    website,
    ist_vermittler,
    dss_load_date,
    dss_record_source
FROM basis
UNION ALL
SELECT CAST(-1 AS BIGINT), N'-1', N'-1', N'Unbekannt', N'-1', N'Unbekannt',
       NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL,
       CAST('1900-01-01' AS DATETIME2), N'SYSTEM'
