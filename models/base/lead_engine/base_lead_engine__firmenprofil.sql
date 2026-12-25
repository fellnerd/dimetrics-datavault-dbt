{#
    Base-Tabelle (incremental, append): base_lead_engine__firmenprofil
    Quelle: landing.lead_engine_datei (source = 'firmenprofil', query_id z. B. 'karriere-profil')
    Grain: eine Zeile je Lauf (run_id), Quelle der Firma (quelle) und company_id
    Payload: $ (quelle, company_id, name, profil_url, website)
    firma_bk = company_id, quelle ist der Kollisionscode der Firma (gleicher hk_firma wie in den Quellen karriere/theirstack).
    Version: 2026-10-26 V1.0 Initialversion
    Version: 2026-10-26 Vollstaendigkeit ueber das Laufprotokoll + Anti-Join statt Ruhezeit (Macro lead_engine_lauf_filter)
    Version: 2026-11-03 Vorfilter auf file_path vor dem JSON-Parsen (ohne neue Daten nur noch Pfad-Scan)
    Version: 2026-12-25 Join auf die Datei ueber source + run_id + file_path (Index statt Vollscan, vorher bis 38 Min.)
#}
{{ config(materialized='incremental', incremental_strategy='append', as_columnstore=false) }}

with neu as (   -- erst die neuen Dateien bestimmen (nur Pfade), dann parsen: TOP + ORDER BY verhindert, dass der Optimierer das JSON aller Dateien vorab liest
    select top (2147483647) f.source, f.run_id, f.file_path
    from {{ source('lead_engine', 'lead_engine_datei') }} f
    where f.source = 'firmenprofil'
      {{ lead_engine_lauf_filter('f') }}
    order by f.file_path
),

items as (
    select
        f.run_id, f.query_id, f.fetched_at, f.file_path,
        j.*
    from neu n
    join {{ source('lead_engine', 'lead_engine_datei') }} f on f.source = n.source and f.run_id = n.run_id and f.file_path = n.file_path   -- Quelle und Lauf zuerst: nur so greift der Index (source, run_id)
    cross apply openjson(f.payload) with (
        quelle       nvarchar(50)   '$.quelle',
        company_id   nvarchar(40)   '$.company_id',
        name         nvarchar(500)  '$.name',
        profil_url   nvarchar(1000) '$.profil_url',
        website      nvarchar(1000) '$.website'
    ) j
),

ranked as (
    select i.*,
           row_number() over (partition by i.run_id, i.quelle, i.company_id order by i.fetched_at desc, i.file_path) as rn
    from items i
    where i.company_id is not null and i.quelle is not null
)

select
    r.run_id,
    r.fetched_at,
    r.quelle,
    r.company_id    as firma_bk,
    r.name          as firma_name,
    r.profil_url,
    r.website       as website_url
from ranked r
where r.rn = 1
