{#
    Base-Tabelle (incremental, append): base_lead_engine__freelancermap_stelle
    Quelle: landing.lead_engine_datei (source = 'freelancermap'), Payload $.items[*]
    Grain: eine Zeile je Lauf (run_id) und Projekt (projekt_id). Dasselbe Projekt kommt im Lauf ueber mehrere Suchbegriffe (query_id) mehrfach vor:
           es zaehlt die Zeile mit dem laengsten Text, query_ids sammelt alle Begriffe, profil_ids kommt aus profil_treffer (ohne Treffer 'ohne-treffer').
    Firma: Anbieter des Projekts (meist Vermittler), ohne ID. BK Firma = normierter Firmenname wie bei Adzuna, '-1' wenn der Name fehlt.
    Hinweis: je Begriff nur die neuesten Projekte. Fehlt ein Projekt im naechsten Lauf, ist es nicht zwingend offline (ist_online bleibt NULL).
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(materialized='incremental', incremental_strategy='append', as_columnstore=false) }}

with neu as (   -- erst die neuen Dateien bestimmen (nur Pfade), dann parsen: TOP + ORDER BY verhindert, dass der Optimierer das JSON aller Dateien vorab liest
    select top (2147483647) f.source, f.run_id, f.file_path
    from {{ source('lead_engine', 'lead_engine_datei') }} f
    where f.source = 'freelancermap'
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
        url                 nvarchar(1000) '$.url',
        titel               nvarchar(500)  '$.titel',
        beschreibung        nvarchar(max)  '$.beschreibung',
        firma               nvarchar(500)  '$.firma',
        orte_json           nvarchar(max)  '$.orte' as json,
        branche             nvarchar(255)  '$.branche',
        endkunde            nvarchar(10)   '$.endkunde',
        bewerbung_pausiert  nvarchar(10)   '$.bewerbung_pausiert',
        n_veroeffentlicht   nvarchar(40)   '$.norm.veroeffentlicht_am',
        n_geaendert         nvarchar(40)   '$.norm.geaendert_am',
        n_ablauf            nvarchar(40)   '$.norm.ablauf_am',
        n_ort               nvarchar(255)  '$.norm.ort',
        n_land              nvarchar(10)   '$.norm.land',
        n_ist_remote        nvarchar(10)   '$.norm.ist_remote',
        n_remote_prozent    nvarchar(20)   '$.norm.remote_prozent',
        n_vertragsart       nvarchar(100)  '$.norm.vertragsart',
        n_laufzeit_monate   nvarchar(20)   '$.norm.laufzeit_monate',
        n_start             nvarchar(100)  '$.norm.start',
        n_budget            nvarchar(255)  '$.norm.budget'
    ) j
    where j.projekt_id is not null and j.projekt_id <> ''
),

queries as (
    select run_id, projekt_id,
           string_agg(query_id, ',') within group (order by query_id) as query_ids
    from (select distinct run_id, projekt_id, query_id from items) d
    group by run_id, projekt_id
),

treffer as (   -- Profile je Lauf und Projekt aus dem JSON-Objekt profil_treffer der Datei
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
           row_number() over (partition by i.run_id, i.projekt_id order by len(coalesce(i.beschreibung, '')) desc, i.fetched_at, i.file_path) as rn
    from items i
)

select
    r.run_id, r.fetched_at,
    r.projekt_id                                                                as stelle_bk,
    coalesce(nullif(lower(ltrim(rtrim(replace(replace(replace(replace(r.firma, char(160), ' '), '   ', ' '), '  ', ' '), '  ', ' ')))), ''), '-1') as firma_bk,
    nullif(ltrim(rtrim(r.firma)), '')                                           as firma_name,
    r.titel, r.url, r.beschreibung,
    (select string_agg(o.[value], ', ') within group (order by try_cast(o.[key] as int)) from openjson(r.orte_json) o) as orte,
    r.branche,
    cast(case when lower(r.endkunde) in ('true', '1') then 1 when lower(r.endkunde) in ('false', '0') then 0 end as int)                     as ist_endkunde,
    cast(case when lower(r.bewerbung_pausiert) in ('true', '1') then 1 when lower(r.bewerbung_pausiert) in ('false', '0') then 0 end as int) as ist_bewerbung_pausiert,
    try_cast(left(r.n_veroeffentlicht, 10) as date)                             as veroeffentlicht_am,
    try_cast(left(r.n_geaendert, 10) as date)                                   as geaendert_am,
    try_cast(left(r.n_ablauf, 10) as date)                                      as ablauf_am,
    nullif(ltrim(rtrim(r.n_ort)), '')                                           as ort,
    nullif(upper(ltrim(rtrim(r.n_land))), '')                                   as land,
    cast(case when lower(r.n_ist_remote) in ('true', '1') then 1 when lower(r.n_ist_remote) in ('false', '0') then 0 end as int)             as ist_remote,
    try_cast(try_cast(r.n_remote_prozent as float) as int)                          as remote_prozent,
    nullif(ltrim(rtrim(r.n_vertragsart)), '')                                   as vertragsart,
    try_cast(try_cast(r.n_laufzeit_monate as float) as int)                         as laufzeit_monate,
    nullif(ltrim(rtrim(r.n_start)), '')                                         as start_text,
    nullif(ltrim(rtrim(r.n_budget)), '')                                        as budget,
    q.query_ids,
    coalesce(t.profil_ids, 'ohne-treffer')                                      as profil_ids
from ranked r
join queries q on q.run_id = r.run_id and q.projekt_id = r.projekt_id
left join treffer t on t.run_id = r.run_id and t.projekt_id = r.projekt_id
where r.rn = 1
