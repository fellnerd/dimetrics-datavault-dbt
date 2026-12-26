{#
    Base-Tabelle (incremental, append): base_lead_engine__website_detail
    Quelle: landing.lead_engine_datei (source = 'website'), $.jobs[*].detail (der Collector liest nur Anzeigen mit passendem Titel)
    Grain: eine Zeile je Lauf (run_id) und Stelle (stelle_bk), nur Anzeigen mit gelesenem Text
    BK Stelle: Domain|normalisierter Titel, Ausdruck wie in base_lead_engine__website_stelle, damit hk_stelle identisch ist.
    text_art: 'jsonld' (Beschreibung aus dem JobPosting der Seite) oder 'seitentext' (ganze Seite samt Menue und Cookie-Hinweis,
              wird erst in bv_stelle_merkmale auf die Anzeige zugeschnitten).
    Fehlgeschlagene Abrufe (kein Text) entfallen: sie wuerden einen frueher gelesenen Text im Satelliten ueberschreiben.
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(materialized='incremental', incremental_strategy='append', as_columnstore=false) }}

with neu as (   -- erst die neuen Dateien bestimmen (nur Pfade), dann parsen: TOP + ORDER BY verhindert, dass der Optimierer das JSON aller Dateien vorab liest
    select top (2147483647) f.source, f.run_id, f.file_path
    from {{ source('lead_engine', 'lead_engine_datei') }} f
    where f.source = 'website'
      {{ lead_engine_lauf_filter('f') }}
    order by f.file_path
),

items as (
    select
        f.run_id, f.fetched_at, f.file_path,
        json_value(f.payload, '$.company.url') as company_url,
        j.*
    from neu n
    join {{ source('lead_engine', 'lead_engine_datei') }} f on f.source = n.source and f.run_id = n.run_id and f.file_path = n.file_path   -- Quelle und Lauf zuerst: nur so greift der Index (source, run_id)
    cross apply openjson(f.payload, '$.jobs') with (
        title           nvarchar(400)  '$.title',
        text_art        nvarchar(20)   '$.detail.quelle',
        beschreibung    nvarchar(max)  '$.detail.beschreibung',
        date_posted     nvarchar(40)   '$.detail.date_posted',
        valid_through   nvarchar(40)   '$.detail.valid_through',
        employment_text nvarchar(200)  '$.detail.employment_type',
        employment_json nvarchar(max)  '$.detail.employment_type' as json,
        plz             nvarchar(20)   '$.detail.plz',
        ort             nvarchar(255)  '$.detail.ort',
        region          nvarchar(100)  '$.detail.region'
    ) j
    where nullif(ltrim(rtrim(j.beschreibung)), '') is not null
),

normalized as (
    select
        i.*,
        lower(case when charindex('/', d.host) > 0
                   then left(d.host, charindex('/', d.host) - 1)
                   else d.host end) as company_domain,
        lower(ltrim(rtrim(replace(replace(i.title, char(160), ' '), '  ', ' ')))) as title_norm
    from items i
    cross apply (select replace(replace(replace(i.company_url, 'https://', ''), 'http://', ''), 'www.', '') as host) d
),

ranked as (   -- dieselbe Stelle mehrfach im Lauf: strukturierte Beschreibung vor Seitentext, dann der juengste Abruf
    select n.*,
           row_number() over (partition by n.run_id, n.company_domain, n.title_norm
                              order by case when n.text_art = 'jsonld' then 0 else 1 end, n.fetched_at desc, n.file_path, len(n.beschreibung) desc) as rn
    from normalized n
    where n.title_norm <> ''
)

select
    r.run_id, r.fetched_at,
    concat(coalesce(r.company_domain, '-1'), '|', r.title_norm)               as stelle_bk,
    r.text_art, r.beschreibung,
    try_cast(left(r.date_posted, 10) as date)                                 as veroeffentlicht_am,
    try_cast(left(r.valid_through, 10) as date)                               as gueltig_bis,
    coalesce(r.employment_text,
             (select string_agg(e.[value], ', ') within group (order by e.[value])
                from openjson(r.employment_json) e))                          as employment_type,
    nullif(r.plz, '') as plz, nullif(r.ort, '') as ort, nullif(r.region, '') as region
from ranked r
where r.rn = 1
