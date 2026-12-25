{#
    Base-Tabelle (incremental, append): base_lead_engine__freelancer_liste
    Quelle: landing.lead_engine_datei (source = 'freelancer', query_id = 'liste')
    Grain: eine Zeile je Lauf (run_id) und Auftrags-ID
    Payload: $.items[*] (auftrags_id, url, titel, beschreibung_kurz, felder.*)
    Profile: profil_treffer ist JSON {"<auftrags_id>": ["<profil>", ...]} je Datei -> profil_ids
    Datumsangaben ohne Jahr: Jahr aus fetched_at (Macro lead_engine_freelancer_datum); Budget bleibt Rohtext.
    Version: 2026-10-26 V1.0 Initialversion
    Version: 2026-10-26 Vollstaendigkeit ueber das Laufprotokoll + Anti-Join statt Ruhezeit (Macro lead_engine_lauf_filter)
    Version: 2026-11-03 Vorfilter auf file_path vor dem JSON-Parsen (ohne neue Daten nur noch Pfad-Scan)
    Version: 2026-12-25 Join auf die Datei ueber source + run_id + file_path (Index statt Vollscan, vorher bis 38 Min.)
#}
{{ config(materialized='incremental', incremental_strategy='append', as_columnstore=false) }}

with neu as (   -- erst die neuen Dateien bestimmen (nur Pfade), dann parsen: TOP + ORDER BY verhindert, dass der Optimierer das JSON aller Dateien vorab liest
    select top (2147483647) f.source, f.run_id, f.file_path
    from {{ source('lead_engine', 'lead_engine_datei') }} f
    where f.source = 'freelancer'
      and f.query_id = 'liste'
      {{ lead_engine_lauf_filter('f') }}
    order by f.file_path
),

items as (
    select
        f.run_id, f.query_id, f.fetched_at, f.file_path, f.profil_treffer,
        j.*
    from neu n
    join {{ source('lead_engine', 'lead_engine_datei') }} f on f.source = n.source and f.run_id = n.run_id and f.file_path = n.file_path   -- Quelle und Lauf zuerst: nur so greift der Index (source, run_id)
    cross apply openjson(f.payload, '$.items') with (
        auftrags_id        nvarchar(40)   '$.auftrags_id',
        url                nvarchar(1000) '$.url',
        titel              nvarchar(500)  '$.titel',
        beschreibung_kurz  nvarchar(max)  '$.beschreibung_kurz',
        budget             nvarchar(200)  '$.felder.Budget',
        platziert          nvarchar(50)   '$.felder.Platziert',
        antworten          nvarchar(20)   '$.felder.Antworten',
        ort                nvarchar(255)  '$.felder.Ort',
        zuletzt_geaendert  nvarchar(50)   '$.felder."Zuletzt geändert"',
        status             nvarchar(100)  '$.felder.Status',
        n_veroeffentlicht  nvarchar(30)  '$.norm.veroeffentlicht_am',
        n_zuletzt_geaendert nvarchar(30) '$.norm.zuletzt_geaendert_am',
        n_reaktionen       int           '$.norm.reaktionen',
        n_status           nvarchar(50)  '$.norm.status',
        n_ist_remote       bit           '$.norm.ist_remote',
        n_ort              nvarchar(255) '$.norm.ort',
        n_land             nvarchar(10)  '$.norm.land',
        n_budget_min       float         '$.norm.budget_min',
        n_budget_max       float         '$.norm.budget_max',
        n_budget_einheit   nvarchar(30)  '$.norm.budget_einheit'
    ) j
),

queries as (
    select run_id, auftrags_id,
           string_agg(query_id, ',') within group (order by query_id) as query_ids
    from (select distinct run_id, auftrags_id, query_id from items) d
    group by run_id, auftrags_id
),

treffer as (   -- Profile je Lauf und Auftrag aus dem JSON-Objekt profil_treffer
    select run_id, auftrags_id,
           string_agg(profil_id, ',') within group (order by profil_id) as profil_ids
    from (
        select distinct i.run_id, t.[key] as auftrags_id, p.[value] as profil_id
        from (select distinct run_id, file_path, profil_treffer from items) i
        cross apply openjson(i.profil_treffer) t
        cross apply openjson(t.[value]) p
        where isjson(i.profil_treffer) = 1
    ) d
    group by run_id, auftrags_id
),

ranked as (
    select i.*,
           row_number() over (partition by i.run_id, i.auftrags_id order by i.fetched_at, i.file_path) as rn
    from items i
)

select
    r.run_id,
    r.fetched_at,
    r.auftrags_id,
    r.titel, r.url, r.beschreibung_kurz, r.budget, r.ort, r.status,
    try_cast(r.n_veroeffentlicht as date)   as norm_veroeffentlicht_am,
    try_cast(r.n_zuletzt_geaendert as date) as norm_zuletzt_geaendert_am,
    r.n_reaktionen                          as norm_reaktionen,
    r.n_status                              as norm_status,
    r.n_ist_remote                          as norm_ist_remote,
    r.n_ort                                 as norm_ort,
    r.n_land                                as norm_land,
    r.n_budget_min                          as norm_budget_min,
    r.n_budget_max                          as norm_budget_max,
    r.n_budget_einheit                      as norm_budget_einheit,
    r.platziert, r.zuletzt_geaendert,
    try_cast(r.antworten as int) as antworten,
    {{ lead_engine_freelancer_datum('r.platziert', 'r.fetched_at') }}         as platziert_am,
    {{ lead_engine_freelancer_datum('r.zuletzt_geaendert', 'r.fetched_at') }} as zuletzt_geaendert_am,
    q.query_ids,
    t.profil_ids
from ranked r
join queries q on q.run_id = r.run_id and q.auftrags_id = r.auftrags_id
left join treffer t on t.run_id = r.run_id and t.auftrags_id = r.auftrags_id
where r.rn = 1
