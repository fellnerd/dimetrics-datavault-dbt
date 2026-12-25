{#
    Base-Tabelle (incremental, append): base_lead_engine__vergabe_stelle
    Quelle: landing.lead_engine_datei (source = 'vergabe', oesterreichische Vergabe-Kerndaten), Payload $.notices[*]
    Grain: eine Zeile je Lauf (run_id) und Bekanntmachung, bei Zuschlaegen eine Zeile je Lauf, Bekanntmachung und Auftragnehmer (stelle_bk).
           Mehrere Versionen derselben Bekanntmachung im Lauf: es zaehlt die hoechste notice_version.
    BK Stelle: Ausschreibung = vergabe_id · Zuschlag = vergabe_id|zuschlag|firma_bk · sonst vergabe_id|<art> (dieselbe vergabe_id kann als Ausschreibung und
               als Zuschlag vorkommen).
    BK Firma: nur bei Zuschlaegen der Auftragnehmer: normierte Firmenbuchnummer, sonst normierter Name, sonst '-1'. Auftraggeber bleiben Attribut (wie TED).
    Natuerliche Personen: Name, Nummer und Ort des Auftragnehmers werden hier verworfen (firma_bk '-1'), nur das Kennzeichen bleibt. Fehlt das
           Kennzeichen oder ist es unbekannt, zaehlt der Auftragnehmer als natuerliche Person.
    Version: 2026-12-25 V1.0 Initialversion
    Version: 2026-12-25 V1.1 profil_ids aus profil_treffer (vorher fest 'ohne-treffer'), fuer Treffer der Suchprofile
#}
{{ config(materialized='incremental', incremental_strategy='append', as_columnstore=false) }}

with neu as (   -- erst die neuen Dateien bestimmen (nur Pfade), dann parsen: TOP + ORDER BY verhindert, dass der Optimierer das JSON aller Dateien vorab liest
    select top (2147483647) f.source, f.run_id, f.file_path
    from {{ source('lead_engine', 'lead_engine_datei') }} f
    where f.source = 'vergabe'
      {{ lead_engine_lauf_filter('f') }}
    order by f.file_path
),

items as (
    select
        f.run_id, f.query_id, f.fetched_at, f.file_path, f.profil_treffer,
        lower(ltrim(rtrim(coalesce(j.art_roh, 'unbekannt')))) as art,
        j.*
    from neu n
    join {{ source('lead_engine', 'lead_engine_datei') }} f on f.source = n.source and f.run_id = n.run_id and f.file_path = n.file_path   -- Quelle und Lauf zuerst: nur so greift der Index (source, run_id)
    cross apply openjson(f.payload, '$.notices') with (   -- Zahlen als Text lesen und unten mit TRY_CAST wandeln: ein unerwarteter Wert bricht sonst den Lauf ab
        vergabe_id          nvarchar(400)  '$.vergabe_id',
        notice_version      nvarchar(50)   '$.notice_version',
        art_roh             nvarchar(50)   '$.art',
        titel               nvarchar(2000) '$.titel',
        beschreibung        nvarchar(max)  '$.beschreibung',
        auftraggeber        nvarchar(500)  '$.auftraggeber',
        auftraggeber_ort    nvarchar(255)  '$.auftraggeber_ort',
        cpv_json            nvarchar(max)  '$.cpv' as json,
        verfahrensart       nvarchar(255)  '$.verfahrensart',
        abgabefrist         nvarchar(60)   '$.abgabefrist',
        veroeffentlicht     nvarchar(60)   '$.veroeffentlicht_am',
        laufzeit_ende       nvarchar(60)   '$.laufzeit_ende',
        laufzeit_monate     nvarchar(20)   '$.laufzeit_monate',
        wert                nvarchar(60)   '$.wert',
        waehrung            nvarchar(10)   '$.waehrung',
        auftragnehmer_json  nvarchar(max)  '$.auftragnehmer' as json,
        ted_nummer          nvarchar(40)   '$.ted_veroeffentlichungsnummer',
        unterlagen_url      nvarchar(2000) '$.unterlagen_url',
        url                 nvarchar(2000) '$.url'
    ) j
    where j.vergabe_id is not null and j.vergabe_id <> ''
),

queries as (
    select run_id, vergabe_id, art,
           string_agg(query_id, ',') within group (order by query_id) as query_ids
    from (select distinct run_id, vergabe_id, art, query_id from items) d
    group by run_id, vergabe_id, art
),

profil_je_datei as (   -- Suchprofile je Datei: profil_treffer ist {"<vergabe_id>": ["p-...", ...]}; ohne Eintrag 'ohne-treffer' (Standard)
    select i.run_id, i.vergabe_id, i.art, coalesce(p.[value] collate database_default, 'ohne-treffer') as profil_id
    from (select distinct run_id, file_path, vergabe_id, art, case when isjson(profil_treffer) = 1 then profil_treffer end as profil_treffer from items) i
    outer apply (select v.[value]
                 from openjson(i.profil_treffer) t
                 cross apply openjson(case when t.[type] = 4 then t.[value] end) v
                 where t.[key] collate database_default = i.vergabe_id collate database_default) p
),

profile as (
    select run_id, vergabe_id, art, string_agg(profil_id, ',') within group (order by profil_id) as profil_ids
    from (select distinct run_id, vergabe_id, art, profil_id from profil_je_datei) d
    group by run_id, vergabe_id, art
),

ranked as (
    select i.*,
           row_number() over (partition by i.run_id, i.vergabe_id, i.art
                              order by try_cast(i.notice_version as float) desc, i.veroeffentlicht desc, len(coalesce(i.beschreibung, '')) desc, i.fetched_at, i.file_path) as rn
    from items i
),

nehmer as (   -- Zuschlag: eine Zeile je Auftragnehmer; ohne Auftragnehmer und bei den anderen Arten genau eine Zeile
    select r.run_id, r.vergabe_id, r.art, a.nr, a.ort_roh,
           case when lower(a.np) in ('false', '0') then 0 when a.nr is not null then 1 end                                                as ist_natuerliche_person,
           case when lower(coalesce(a.np, '')) not in ('false', '0') then null else nullif(ltrim(rtrim(a.name_roh)), '') end             as firma_name,
           case when lower(coalesce(a.np, '')) not in ('false', '0') then null else {{ lead_engine_fn_norm('a.fn_roh') }} end            as fn_roh
    from ranked r
    outer apply (
        select o.[key] as nr, w.name_roh, w.fn_roh, w.ort_roh, w.np
        from openjson(r.auftragnehmer_json) o
        cross apply openjson(case when o.[type] = 5 then o.[value] end) with (
            name_roh nvarchar(500) '$.name',
            fn_roh   nvarchar(60)  '$.firmenbuchnummer',
            ort_roh  nvarchar(255) '$.ort',
            np       nvarchar(10)  '$.natuerliche_person'
        ) w
        where r.art = 'zuschlag'
    ) a
    where r.rn = 1
),

nehmer_bk as (   -- Firmenbuchnummer nur in gueltiger Form (Ziffern + Pruefbuchstabe); sonst zaehlt der Name
    select x.*,
           coalesce(x.fn,
                    nullif(lower(ltrim(rtrim(replace(replace(replace(replace(x.firma_name, char(160), ' '), '   ', ' '), '  ', ' '), '  ', ' ')))), ''),
                    '-1') as firma_bk
    from (select n.*,
                 case when n.fn_roh like '[1-9]%[a-z]' and len(n.fn_roh) <= 8 and patindex('%[^0-9]%', n.fn_roh) = len(n.fn_roh) then n.fn_roh end as fn
          from nehmer n) x
),

nehmer_eindeutig as (   -- derselbe Auftragnehmer in mehreren Losen: eine Zeile
    select b.*,
           row_number() over (partition by b.run_id, b.vergabe_id, b.art, b.firma_bk order by b.ist_natuerliche_person, try_cast(b.nr as int)) as rn
    from nehmer_bk b
)

select
    r.run_id, r.fetched_at,
    cast(case r.art when 'ausschreibung' then r.vergabe_id
                    when 'zuschlag'      then concat(r.vergabe_id, '|zuschlag|', e.firma_bk)
                    else concat(r.vergabe_id, '|', r.art) end as nvarchar(1000))  as stelle_bk,
    e.firma_bk,
    r.vergabe_id, r.notice_version, r.art,
    r.titel, r.beschreibung, r.auftraggeber, r.auftraggeber_ort,
    (select string_agg(c.[value], ', ') within group (order by c.[value])
       from (select distinct x.[value] from openjson(r.cpv_json) x) c)            as cpv,
    r.verfahrensart,
    try_cast(left(r.abgabefrist, 10) as date)                                     as abgabefrist,
    try_cast(left(r.veroeffentlicht, 10) as date)                                 as veroeffentlicht_am,
    try_cast(left(r.laufzeit_ende, 10) as date)                                   as laufzeit_ende,
    nullif(try_cast(try_cast(r.laufzeit_monate as float) as int), 0)               as laufzeit_monate,   -- unter einem Monat: keine Angabe
    try_cast(try_cast(r.wert as float) as decimal(18, 2))                         as wert,
    r.waehrung,
    e.firma_name,
    cast(e.fn as nvarchar(30))                                                    as firmenbuchnummer,
    case when e.firma_bk <> '-1' then nullif(ltrim(rtrim(e.ort_roh)), '') end     as firma_ort,
    e.ist_natuerliche_person,
    nullif(substring(ltrim(rtrim(r.ted_nummer)), patindex('%[^0]%', ltrim(rtrim(r.ted_nummer)) + 'x'), 40), '') as ted_nummer,   -- wie TED publication-number, ohne fuehrende Nullen
    r.unterlagen_url, r.url,
    q.query_ids,
    pr.profil_ids                                                                as profil_ids
from ranked r
join nehmer_eindeutig e on e.run_id = r.run_id and e.vergabe_id = r.vergabe_id and e.art = r.art and e.rn = 1
join queries q on q.run_id = r.run_id and q.vergabe_id = r.vergabe_id and q.art = r.art
join profile pr on pr.run_id = r.run_id and pr.vergabe_id = r.vergabe_id and pr.art = r.art
where r.rn = 1
