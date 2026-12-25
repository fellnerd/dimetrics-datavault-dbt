{#
    Base-Tabelle (incremental, append): base_lead_engine__derstandard_stelle
    Quelle: landing.lead_engine_datei (source = 'derstandard'), Payload $.items[*]
    Grain: eine Zeile je Lauf (run_id) und Anzeige (stelle_id). Kommt die ID im Lauf mehrfach vor (mehrere Suchbegriffe), zaehlt die Zeile mit dem laengsten Text,
           bei Gleichstand die juengste (fetched_at); query_ids sammelt alle Begriffe, profil_ids kommt aus profil_treffer (ohne Treffer 'ohne-treffer').
    Firma: Arbeitgeber, ohne ID. BK Firma = normierter Firmenname wie bei Adzuna, '-1' wenn der Name fehlt.
    Leere beschreibung: die Anzeige war beim ersten Abruf schon weg.
    Hinweis: je Suche nur die ersten 20 Treffer, nicht nach Datum sortiert. Fehlen heisst nicht offline (ist_online bleibt NULL).
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(materialized='incremental', incremental_strategy='append', as_columnstore=false) }}

with neu as (   -- erst die neuen Dateien bestimmen (nur Pfade), dann parsen: TOP + ORDER BY verhindert, dass der Optimierer das JSON aller Dateien vorab liest
    select top (2147483647) f.source, f.run_id, f.file_path
    from {{ source('lead_engine', 'lead_engine_datei') }} f
    where f.source = 'derstandard'
      {{ lead_engine_lauf_filter('f') }}
    order by f.file_path
),

items as (
    select
        f.run_id, f.query_id, f.fetched_at, f.file_path, f.profil_treffer,
        j.*
    from neu n
    join {{ source('lead_engine', 'lead_engine_datei') }} f on f.source = n.source and f.run_id = n.run_id and f.file_path = n.file_path   -- Quelle und Lauf zuerst: nur so greift der Index (source, run_id)
    cross apply openjson(f.payload, '$.items') with (   -- Zahlen und Wahr/Falsch als Text lesen und unten mit TRY_CAST wandeln: ein unerwarteter Wert bricht sonst den Lauf ab
        stelle_id           nvarchar(40)   '$.stelle_id',
        firma               nvarchar(500)  '$.firma',
        titel               nvarchar(500)  '$.titel',
        url                 nvarchar(1000) '$.url',
        beschreibung        nvarchar(max)  '$.beschreibung',
        orte_json           nvarchar(max)  '$.orte' as json,
        schlagworte_json    nvarchar(max)  '$.schlagworte' as json,
        branchen_json       nvarchar(max)  '$.branchen' as json,
        beschaeftigungsarten_json nvarchar(max)  '$.beschaeftigungsarten' as json,
        bewerbungsart       nvarchar(40)   '$.bewerbungsart',
        n_veroeffentlicht   nvarchar(40)   '$.norm.veroeffentlicht_am',
        n_geaendert         nvarchar(40)   '$.norm.geaendert_am',
        n_ablauf            nvarchar(40)   '$.norm.ablauf_am',
        n_ort               nvarchar(255)  '$.norm.ort',
        n_plz               nvarchar(10)   '$.norm.plz',
        n_region            nvarchar(100)  '$.norm.region',
        n_land              nvarchar(10)   '$.norm.land',
        n_ist_remote        nvarchar(10)   '$.norm.ist_remote',
        n_homeoffice        nvarchar(10)   '$.norm.homeoffice',
        n_vertragsart       nvarchar(255)  '$.norm.vertragsart',
        n_gehalt_min        nvarchar(40)   '$.norm.gehalt_min',
        n_gehalt_intervall  nvarchar(20)   '$.norm.gehalt_intervall'
    ) j
    where j.stelle_id is not null and j.stelle_id <> ''
),

queries as (
    select run_id, stelle_id,
           string_agg(query_id, ',') within group (order by query_id) as query_ids
    from (select distinct run_id, stelle_id, query_id from items) d
    group by run_id, stelle_id
),

treffer as (   -- Profile je Lauf und ID aus dem JSON-Objekt profil_treffer der Datei
    select run_id, stelle_id,
           string_agg(profil_id, ',') within group (order by profil_id) as profil_ids
    from (
        select distinct i.run_id, t.[key] collate database_default as stelle_id, p.[value] as profil_id
        from (select distinct run_id, file_path, case when isjson(profil_treffer) = 1 then profil_treffer end as profil_treffer from items) i
        cross apply openjson(i.profil_treffer) t
        cross apply openjson(case when t.[type] = 4 then t.[value] end) p
    ) d
    group by run_id, stelle_id
),

ranked as (
    select i.*,
           row_number() over (partition by i.run_id, i.stelle_id order by len(coalesce(i.beschreibung, '')) desc, i.fetched_at desc, i.file_path) as rn
    from items i
)

select
    r.run_id, r.fetched_at,
    r.stelle_id                                                               as stelle_bk,
    coalesce(nullif(lower(ltrim(rtrim(replace(replace(replace(replace(r.firma, char(160), ' '), '   ', ' '), '  ', ' '), '  ', ' ')))), ''), '-1') as firma_bk,
    nullif(ltrim(rtrim(r.firma)), '')                                           as firma_name,
    r.titel,
    r.url,
    r.beschreibung,
    (select string_agg(o.[value], ', ') within group (order by try_cast(o.[key] as int)) from openjson(r.orte_json) o) as orte,
    (select string_agg(o.[value], ', ') within group (order by try_cast(o.[key] as int)) from openjson(r.schlagworte_json) o) as schlagworte,
    (select string_agg(o.[value], ', ') within group (order by try_cast(o.[key] as int)) from openjson(r.branchen_json) o) as branchen,
    (select string_agg(o.[value], ', ') within group (order by try_cast(o.[key] as int)) from openjson(r.beschaeftigungsarten_json) o) as beschaeftigungsarten,
    nullif(ltrim(rtrim(r.bewerbungsart)), '')                                   as bewerbungsart,
    try_cast(left(r.n_veroeffentlicht, 10) as date)                             as veroeffentlicht_am,
    try_cast(left(r.n_geaendert, 10) as date)                                   as geaendert_am,
    try_cast(left(r.n_ablauf, 10) as date)                                      as ablauf_am,
    nullif(ltrim(rtrim(r.n_ort)), '')                                           as ort,
    nullif(ltrim(rtrim(r.n_plz)), '')                                           as plz,
    nullif(ltrim(rtrim(r.n_region)), '')                                        as region,
    nullif(upper(ltrim(rtrim(r.n_land))), '')                                   as land,
    cast(case when lower(r.n_ist_remote) in ('true', '1') then 1 when lower(r.n_ist_remote) in ('false', '0') then 0 end as int) as ist_remote,
    cast(case when lower(r.n_homeoffice) in ('true', '1') then 1 when lower(r.n_homeoffice) in ('false', '0') then 0 end as int) as ist_homeoffice,
    nullif(ltrim(rtrim(r.n_vertragsart)), '')                                   as vertragsart,
    try_cast(try_cast(r.n_gehalt_min as float) as decimal(18, 2))               as gehalt_min,
    nullif(ltrim(rtrim(r.n_gehalt_intervall)), '')                              as gehalt_intervall,
    q.query_ids                                                                 as query_ids,
    coalesce(t.profil_ids, 'ohne-treffer')                                      as profil_ids
from ranked r
join queries q on q.run_id = r.run_id and q.stelle_id = r.stelle_id
left join treffer t on t.run_id = r.run_id and t.stelle_id = r.stelle_id
where r.rn = 1
