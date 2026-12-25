{#
    Base-Tabelle (incremental, append): base_lead_engine__freelancer_auftrag
    Quelle: landing.lead_engine_datei (source = 'freelancer', query_id = 'details')
    Grain: eine Zeile je Lauf (run_id) und Auftrags-ID (Detaildatei)
    Payload: $ (titel, beschreibung, kategorie_pfad, kategorie_slug, felder.*, anzahl_reaktionen)
    Die Auftrags-ID steht im Payload ($.auftrags_id), ersatzweise in query_params.
    Version: 2026-10-26 V1.0 Initialversion
    Version: 2026-10-26 V1.1 profil_ids aus profil_treffer der Detaildatei
    Version: 2026-10-26 Vollstaendigkeit ueber das Laufprotokoll + Anti-Join statt Ruhezeit (Macro lead_engine_lauf_filter)
    Version: 2026-11-03 Vorfilter auf file_path vor dem JSON-Parsen (ohne neue Daten nur noch Pfad-Scan)
    Version: 2026-12-25 Join auf die Datei ueber source + run_id + file_path (Index statt Vollscan, vorher bis 38 Min.)
#}
{{ config(materialized='incremental', incremental_strategy='append', as_columnstore=false) }}

with neu as (   -- erst die neuen Dateien bestimmen (nur Pfade), dann parsen: TOP + ORDER BY verhindert, dass der Optimierer das JSON aller Dateien vorab liest
    select top (2147483647) f.source, f.run_id, f.file_path
    from {{ source('lead_engine', 'lead_engine_datei') }} f
    where f.source = 'freelancer'
      and f.query_id = 'details'
      {{ lead_engine_lauf_filter('f') }}
    order by f.file_path
),

items as (
    select
        f.run_id, f.query_id, f.fetched_at, f.file_path, f.profil_treffer,
        coalesce(j.auftrags_id, json_value(f.query_params, '$.auftrags_id')) as auftrags_id,
        j.titel, j.url,
        j.beschreibung,   -- OPENJSON statt JSON_VALUE: JSON_VALUE liefert bei Texten ueber 4000 Zeichen NULL
        j.kategorie_pfad_json, j.kategorie_slug, j.budget, j.veroeffentlicht, j.ort,
        j.zuletzt_geaendert, j.status, j.anzahl_reaktionen,
        j.n_veroeffentlicht, j.n_zuletzt_geaendert, j.n_reaktionen, j.n_status, j.n_ist_remote, j.n_ort, j.n_land,
        j.n_budget_min, j.n_budget_max, j.n_budget_einheit
    from neu n
    join {{ source('lead_engine', 'lead_engine_datei') }} f on f.source = n.source and f.run_id = n.run_id and f.file_path = n.file_path   -- Quelle und Lauf zuerst: nur so greift der Index (source, run_id)
    cross apply openjson(f.payload) with (
        auftrags_id          nvarchar(40)   '$.auftrags_id',
        titel                nvarchar(500)  '$.titel',
        url                  nvarchar(1000) '$.url',
        beschreibung         nvarchar(max)  '$.beschreibung',
        kategorie_pfad_json  nvarchar(max)  '$.kategorie_pfad' as json,
        kategorie_slug       nvarchar(255)  '$.kategorie_slug',
        budget               nvarchar(200)  '$.felder.Budget',
        veroeffentlicht      nvarchar(50)   '$.felder."Veröffentlicht"',
        ort                  nvarchar(255)  '$.felder.Ort',
        zuletzt_geaendert    nvarchar(50)   '$.felder."Zuletzt geändert"',
        status               nvarchar(100)  '$.felder.Status',
        anzahl_reaktionen    int            '$.anzahl_reaktionen',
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

ranked as (
    select i.*,
           row_number() over (partition by i.run_id, i.auftrags_id order by i.fetched_at desc, i.file_path) as rn
    from items i
    where i.auftrags_id is not null
)

select
    r.run_id,
    r.fetched_at,
    r.auftrags_id,
    r.titel, r.url, r.beschreibung,
    (select string_agg(p.[value], ' > ') within group (order by try_cast(p.[key] as int))
       from openjson(r.kategorie_pfad_json) p)                                  as kategorie_pfad,
    r.kategorie_slug, r.budget, r.ort, r.status,
    r.veroeffentlicht, r.zuletzt_geaendert,
    r.anzahl_reaktionen,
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
    -- Profile der Detaildatei: profil_treffer ist {"<auftrags_id>": ["<profil>", ...]}, Join ueber den OPENJSON-Schluessel
    (select string_agg(v.[value], ',') within group (order by v.[value])
       from (select distinct pv.[value]
               from openjson(case when isjson(r.profil_treffer) = 1 then r.profil_treffer else '{}' end) t
               cross apply openjson(t.[value]) pv
              where t.[key] collate database_default = r.auftrags_id) v)                                       as profil_ids,
    {{ lead_engine_freelancer_datum('r.veroeffentlicht', 'r.fetched_at') }}      as veroeffentlicht_am,
    {{ lead_engine_freelancer_datum('r.zuletzt_geaendert', 'r.fetched_at') }}    as zuletzt_geaendert_am
from ranked r
where r.rn = 1
