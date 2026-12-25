{#
    Base-Tabelle (incremental, append): base_lead_engine__hays_stelle
    Quelle: landing.lead_engine_datei (source = 'hays'), Payload $.items[*]
    Grain: eine Zeile je Lauf (run_id) und Projekt (projekt_id). Kommt die ID im Lauf mehrfach vor (mehrere Suchbegriffe), zaehlt die Zeile mit dem laengsten Text,
           bei Gleichstand die juengste (fetched_at); query_ids sammelt alle Begriffe, profil_ids kommt aus profil_treffer (ohne Treffer 'ohne-treffer').
    Firma: Hays ist Vermittler (firma immer "Hays", Endkunde anonym), ist_vermittler steht am Projekt. BK Firma = normierter Name, '-1' ohne Namen.
    ist_volltext = 0: beschreibung ist nur der Anriss der Trefferliste.
    Hinweis: je Begriff nur die neuesten Projekte. Fehlt ein Projekt im naechsten Lauf, ist es nicht zwingend offline (ist_online bleibt NULL).
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(materialized='incremental', incremental_strategy='append', as_columnstore=false) }}

with neu as (   -- erst die neuen Dateien bestimmen (nur Pfade), dann parsen: TOP + ORDER BY verhindert, dass der Optimierer das JSON aller Dateien vorab liest
    select top (2147483647) f.source, f.run_id, f.file_path
    from {{ source('lead_engine', 'lead_engine_datei') }} f
    where f.source = 'hays'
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
        projekt_id          nvarchar(40)   '$.projekt_id',
        firma               nvarchar(500)  '$.firma',
        titel               nvarchar(500)  '$.titel',
        url                 nvarchar(1000) '$.url',
        beschreibung        nvarchar(max)  '$.beschreibung',
        orte_json           nvarchar(max)  '$.orte' as json,
        region              nvarchar(255)  '$.region',
        branche             nvarchar(255)  '$.branche',
        volltext            nvarchar(10)   '$.volltext',
        vermittler          nvarchar(10)   '$.ist_vermittler',
        vertragsart_text    nvarchar(255)  '$.vertragsart_text',
        beschaeftigungsart_json nvarchar(max)  '$.beschaeftigungsart' as json,
        n_veroeffentlicht   nvarchar(40)   '$.norm.veroeffentlicht_am',
        n_ort               nvarchar(255)  '$.norm.ort',
        n_land              nvarchar(10)   '$.norm.land',
        n_ist_remote        nvarchar(10)   '$.norm.ist_remote',
        n_remote_prozent    nvarchar(20)   '$.norm.remote_prozent',
        n_vertragsart       nvarchar(100)  '$.norm.vertragsart',
        n_laufzeit_monate   nvarchar(20)   '$.norm.laufzeit_monate',
        n_start             nvarchar(100)  '$.norm.start'
    ) j
    where j.projekt_id is not null and j.projekt_id <> ''
),

queries as (
    select run_id, projekt_id,
           string_agg(query_id, ',') within group (order by query_id) as query_ids
    from (select distinct run_id, projekt_id, query_id from items) d
    group by run_id, projekt_id
),

treffer as (   -- Profile je Lauf und ID aus dem JSON-Objekt profil_treffer der Datei
    select run_id, projekt_id,
           string_agg(profil_id, ',') within group (order by profil_id) as profil_ids
    from (
        select distinct i.run_id, t.[key] collate database_default as projekt_id, p.[value] as profil_id
        from (select distinct run_id, file_path, case when isjson(profil_treffer) = 1 then profil_treffer end as profil_treffer from items) i
        cross apply openjson(i.profil_treffer) t
        cross apply openjson(case when t.[type] = 4 then t.[value] end) p
    ) d
    group by run_id, projekt_id
),

ranked as (
    select i.*,
           row_number() over (partition by i.run_id, i.projekt_id order by len(coalesce(i.beschreibung, '')) desc, i.fetched_at desc, i.file_path) as rn
    from items i
)

select
    r.run_id, r.fetched_at,
    r.projekt_id                                                              as stelle_bk,
    coalesce(nullif(lower(ltrim(rtrim(replace(replace(replace(replace(r.firma, char(160), ' '), '   ', ' '), '  ', ' '), '  ', ' ')))), ''), '-1') as firma_bk,
    nullif(ltrim(rtrim(r.firma)), '')                                           as firma_name,
    r.titel,
    r.url,
    r.beschreibung,
    (select string_agg(o.[value], ', ') within group (order by try_cast(o.[key] as int)) from openjson(r.orte_json) o) as orte,
    nullif(ltrim(rtrim(r.region)), '')                                          as region,
    nullif(ltrim(rtrim(r.branche)), '')                                         as branche,
    cast(case when lower(r.volltext) in ('true', '1') then 1 when lower(r.volltext) in ('false', '0') then 0 end as int) as ist_volltext,
    cast(case when lower(r.vermittler) in ('true', '1') then 1 when lower(r.vermittler) in ('false', '0') then 0 end as int) as ist_vermittler,
    nullif(ltrim(rtrim(r.vertragsart_text)), '')                                as vertragsart_text,
    (select string_agg(o.[value], ', ') within group (order by try_cast(o.[key] as int)) from openjson(r.beschaeftigungsart_json) o) as beschaeftigungsart,
    try_cast(left(r.n_veroeffentlicht, 10) as date)                             as veroeffentlicht_am,
    nullif(ltrim(rtrim(r.n_ort)), '')                                           as ort,
    nullif(upper(ltrim(rtrim(r.n_land))), '')                                   as land,
    cast(case when lower(r.n_ist_remote) in ('true', '1') then 1 when lower(r.n_ist_remote) in ('false', '0') then 0 end as int) as ist_remote,
    try_cast(try_cast(r.n_remote_prozent as float) as int)                      as remote_prozent,
    nullif(ltrim(rtrim(r.n_vertragsart)), '')                                   as vertragsart,
    try_cast(try_cast(r.n_laufzeit_monate as float) as int)                     as laufzeit_monate,
    nullif(ltrim(rtrim(r.n_start)), '')                                         as start_text,
    q.query_ids                                                                 as query_ids,
    coalesce(t.profil_ids, 'ohne-treffer')                                      as profil_ids
from ranked r
join queries q on q.run_id = r.run_id and q.projekt_id = r.projekt_id
left join treffer t on t.run_id = r.run_id and t.projekt_id = r.projekt_id
where r.rn = 1
