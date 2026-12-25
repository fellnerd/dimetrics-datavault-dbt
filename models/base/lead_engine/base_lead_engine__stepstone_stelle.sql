{#
    Base-Tabelle (incremental, append): base_lead_engine__stepstone_stelle
    Quelle: landing.lead_engine_datei (source = 'stepstone'), Payload $.items[*]
    Grain: eine Zeile je Lauf (run_id) und Anzeige (job_id). Kommt die ID im Lauf mehrfach vor (mehrere Suchbegriffe), zaehlt die Zeile mit dem laengsten Text,
           bei Gleichstand die juengste (fetched_at); query_ids sammelt alle Begriffe, profil_ids kommt aus profil_treffer (ohne Treffer 'ohne-treffer').
    Firma: Arbeitgeber; BK Firma = normierter Firmenname wie bei Adzuna, '-1' bei anonymen Anzeigen. Die StepStone-Firmen-ID bleibt Attribut.
    Dateien: Trefferlisten je Suchbegriff und die Datei der Anzeigenseiten (query_id 'details', zaehlt nicht als Suchbegriff in query_ids). Im ersten Lauf einer
             Anzeige liegt die Listenzeile ohne Detail VOR der Detailzeile: die Zeile mit Text gewinnt. beschreibung, branche, land und vertragsart sind NULL,
             bis die Anzeigenseite einmal gelesen wurde. treffer_art ist 'phrase', wenn irgendeine Suche des Laufs die Phrase gefunden hat.
    Hinweis: je Suche nur die erste Seite (nach Relevanz). Fehlen heisst nicht offline (ist_online bleibt NULL).
    Version: 2026-12-25 V1.0 Initialversion
#}
{{ config(materialized='incremental', incremental_strategy='append', as_columnstore=false) }}

with neu as (   -- erst die neuen Dateien bestimmen (nur Pfade), dann parsen: TOP + ORDER BY verhindert, dass der Optimierer das JSON aller Dateien vorab liest
    select top (2147483647) f.source, f.run_id, f.file_path
    from {{ source('lead_engine', 'lead_engine_datei') }} f
    where f.source = 'stepstone'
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
        job_id              nvarchar(40)   '$.job_id',
        firma               nvarchar(500)  '$.firma',
        titel               nvarchar(500)  '$.titel',
        url                 nvarchar(1000) '$.url',
        anriss              nvarchar(max)  '$.anriss',
        beschreibung        nvarchar(max)  '$.beschreibung',
        firma_id_quelle     nvarchar(40)   '$.firma_id',
        anonym              nvarchar(10)   '$.anonym',
        orte_json           nvarchar(max)  '$.orte' as json,
        branche             nvarchar(255)  '$.branche',
        treffer_art         nvarchar(20)   '$.treffer_art',
        n_veroeffentlicht   nvarchar(40)   '$.norm.veroeffentlicht_am',
        n_ablauf            nvarchar(40)   '$.norm.ablauf_am',
        n_ort               nvarchar(255)  '$.norm.ort',
        n_land              nvarchar(10)   '$.norm.land',
        n_ist_remote        nvarchar(10)   '$.norm.ist_remote',
        n_homeoffice        nvarchar(20)   '$.norm.homeoffice',
        n_vertragsart       nvarchar(100)  '$.norm.vertragsart'
    ) j
    where j.job_id is not null and j.job_id <> ''
),

queries as (
    select run_id, job_id,
           string_agg(query_id, ',') within group (order by query_id) as query_ids
    from (select distinct run_id, job_id, query_id from items where query_id <> 'details') d
    group by run_id, job_id
),

treffer as (   -- Profile je Lauf und ID aus dem JSON-Objekt profil_treffer der Datei
    select run_id, job_id,
           string_agg(profil_id, ',') within group (order by profil_id) as profil_ids
    from (
        select distinct i.run_id, t.[key] collate database_default as job_id, p.[value] as profil_id
        from (select distinct run_id, file_path, case when isjson(profil_treffer) = 1 then profil_treffer end as profil_treffer from items) i
        cross apply openjson(i.profil_treffer) t
        cross apply openjson(case when t.[type] = 4 then t.[value] end) p
    ) d
    group by run_id, job_id
),

art as (   -- 'phrase' vor 'unscharf'
    select run_id, job_id, min(nullif(treffer_art, '')) as treffer_art
    from items
    group by run_id, job_id
),

ranked as (
    select i.*,
           row_number() over (partition by i.run_id, i.job_id order by len(coalesce(i.beschreibung, '')) desc, i.fetched_at desc, i.file_path) as rn
    from items i
)

select
    r.run_id, r.fetched_at,
    r.job_id                                                                  as stelle_bk,
    coalesce(nullif(lower(ltrim(rtrim(replace(replace(replace(replace(r.firma, char(160), ' '), '   ', ' '), '  ', ' '), '  ', ' ')))), ''), '-1') as firma_bk,
    nullif(ltrim(rtrim(r.firma)), '')                                           as firma_name,
    r.titel,
    r.url,
    r.anriss,
    r.beschreibung,
    nullif(ltrim(rtrim(r.firma_id_quelle)), '')                                 as firma_id_quelle,
    cast(case when lower(r.anonym) in ('true', '1') then 1 when lower(r.anonym) in ('false', '0') then 0 end as int) as ist_anonym,
    (select string_agg(o.[value], ', ') within group (order by try_cast(o.[key] as int)) from openjson(r.orte_json) o) as orte,
    nullif(ltrim(rtrim(r.branche)), '')                                         as branche,
    a.treffer_art,
    try_cast(left(r.n_veroeffentlicht, 10) as date)                             as veroeffentlicht_am,
    try_cast(left(r.n_ablauf, 10) as date)                                      as ablauf_am,
    nullif(ltrim(rtrim(r.n_ort)), '')                                           as ort,
    nullif(upper(ltrim(rtrim(r.n_land))), '')                                   as land,
    cast(case when lower(r.n_ist_remote) in ('true', '1') then 1 when lower(r.n_ist_remote) in ('false', '0') then 0 end as int) as ist_remote,
    nullif(ltrim(rtrim(r.n_homeoffice)), '')                                    as homeoffice,
    nullif(ltrim(rtrim(r.n_vertragsart)), '')                                   as vertragsart,
    coalesce(q.query_ids, 'details')                                            as query_ids,
    coalesce(t.profil_ids, 'ohne-treffer')                                      as profil_ids
from ranked r
left join queries q on q.run_id = r.run_id and q.job_id = r.job_id
left join treffer t on t.run_id = r.run_id and t.job_id = r.job_id
join art a on a.run_id = r.run_id and a.job_id = r.job_id
where r.rn = 1
