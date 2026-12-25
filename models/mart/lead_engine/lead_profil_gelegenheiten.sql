{#
    Mart (Tabelle, Tageslauf): lead_profil_gelegenheiten
    Grain: 1 Zeile je (profil, gelegenheit_id) fuer aktive Suchprofile ausser 'data-und-bi'. Ohne steuerung.profil leer.
    Grundlage sind alle Gelegenheiten (bv_gelegenheit_score), auch die im Standardprofil ausgeschlossenen; die Ausschluesse des
    Standardprofils (Lead-Status und Sperrliste aus dem Suchprofil) gelten hier nicht.
    Aufnahme: mindestens ein Suchbegriff trifft (Regeln wie bv_stelle_thema, ueber alle Stellen der Gelegenheit); kein Ausschlussbegriff im Titel;
      veroeffentlicht oder gesehen in den letzten 30 Tagen (Ausschreibungen: Abgabefrist offen); ohne Vorinformationen und alte Zuschlaege oder
      solche ohne Firma; wenn das Profil Quellen nennt, muss eine Quelle der Gelegenheit darunter sein.
      Ziel 'anstellung': nur Stellenanzeigen (keine Projekte, Ausschreibungen, Zuschlaege). Ziel 'auftraege': ohne Festanstellung ueber Vermittler.
    Vorscore 0-100:
      p_thema  0-50  Titeltreffer: 35, je weiterer Titelbegriff +8, je Textbegriff +3; nur Text: 15, je weiterer +5, hoechstens 30
      p_typ    0-15  auftraege: A1/A2/A3 15, B1 10, C 8, B2 5 · anstellung: Vollzeit/Teilzeit 15, unbekannt 10, befristet 8, Praktikum/Lehre 0
      p_region 0-20  gewuenscht remote und remote 20; Bundesland passt oder 'Österreich' (jede Stelle in AT) 20, bei Ersatz-Ort 10; ohne Regionsvorgabe 10
      p_frische 0-15 bis 3/7/14/30 Tage 15/12/8/4; Ausschreibung mit offener Frist mindestens 8, ab 7 Tagen Restlaufzeit 12, ab 14 Tagen 15
      p_passung, p_bonus 0
      p_abzug  Ausschlussbegriff nur im Text -15; auftraege: Firmenstelle ueber Personalvermittlung -10
    Zusaetzlich (nicht in den Views): master_firma_bk, branche, ist_vermittler, ist_personalvermittlung, erste_/letzte_sichtung, ist_dublette
    (je Profil) und inhalt_geaendert_am (wie lead_gelegenheiten).
    Schluessel: (profil, gelegenheit_id), dazu Index (profil, vorscore desc).
    Version: 2026-12-25 V1.0 Initialversion
    Version: 2026-12-25 V1.1 gefunden_am (wie lead_gelegenheiten)
#}
{{ config(materialized='table', as_columnstore=false, tags=['report'],
          post_hook=["alter table {{ this }} alter column [profil] varchar(40) not null",
                     "alter table {{ this }} alter column [gelegenheit_id] char(32) not null",
                     "alter table {{ this }} add primary key clustered ([profil], [gelegenheit_id])",
                     "create nonclustered index [ix_{{ this.name }}_vorscore] on {{ this }} ([profil], [vorscore] desc)"]) }}

with profil as (
    {{ lead_engine_profile() }}
),

passend as (
    select p.profil, p.ziel, t.n_titel, t.n_text, t.aus_text, t.such_themen,
           case when lower(json_value(p.suche, '$.remote')) = 'true' then 1 else 0 end as will_remote,
           (select count(*) from openjson(p.suche, '$.regionen')) as anzahl_regionen,
           case when exists (select 1 from openjson(p.suche, '$.regionen') r where r.[value] collate database_default = x.bundesland) then 1 else 0 end as region_passt,
           case when exists (select 1 from openjson(p.suche, '$.regionen') r where r.[value] collate database_default = N'Österreich') then 1 else 0 end as ganz_at,
           x.*
    from {{ ref('bv_profil_treffer') }} t
    join profil p on p.profil = t.profil
    join {{ ref('bv_gelegenheit_score') }} x on x.cluster_key = t.cluster_key
    join {{ ref('bv_gelegenheit_basis') }} b on b.cluster_key = t.cluster_key
    where t.n_titel + t.n_text > 0
      and t.aus_titel = 0
      and (x.veroeffentlicht_am >= dateadd(day, -30, cast(getdate() as date))
           or x.letzte_sichtung >= dateadd(day, -30, cast(getdate() as date))
           or (x.lead_typ = 'A3' and x.frist_am >= cast(getdate() as date)))
      and case when x.lead_typ = 'A3' and x.frist_am < cast(getdate() as date) then 1 else 0 end = 0
      -- je ein CASE: NULL-Werte duerfen die Zeile nicht verwerfen
      and case when b.vergabe_art = 'vorinformation' then 1
               when b.vergabe_art = 'zuschlag' and (x.master_firma_bk is null or x.veroeffentlicht_am < dateadd(day, -30, cast(getdate() as date))) then 1
               when x.quelle = 'vergabe' and x.lead_typ is null then 1 else 0 end = 0
      and case when p.ziel = 'anstellung'
               then case when x.quelle in ('freelancer', 'freelancermap', 'hays', 'ted', 'vergabe') or x.vertragsart in ('freiberuflich', 'projekt')
                           or b.aus_projektarbeit = 1 or b.aus_projekte_suche = 1 then 0 else 1 end
               else case when x.lead_typ is null then 0 else 1 end end = 1
      and (not exists (select 1 from openjson(p.quellen))
           or exists (select 1 from string_split(x.quellen_im_cluster, ',') q
                      join openjson(p.quellen) o on o.[value] collate database_default = ltrim(rtrim(q.[value]))))
),

punkte as (
    select k.*,
           cast(case when k.n_titel > 0 then case when 27 + 8 * k.n_titel + 3 * k.n_text > 50 then 50 else 27 + 8 * k.n_titel + 3 * k.n_text end
                     else case when 10 + 5 * k.n_text > 30 then 30 else 10 + 5 * k.n_text end end as int) as q_thema,
           cast(case when k.ziel = 'anstellung'
                     then case when k.vertragsart in ('praktikum', 'lehre') then 0 when k.vertragsart = 'befristet' then 8
                               when k.vertragsart is null then 10 else 15 end
                     else case when k.lead_typ in ('A1', 'A2', 'A3') then 15 when k.lead_typ = 'B1' then 10 when k.lead_typ = 'C' then 8 else 5 end
                end as int) as q_typ,
           cast(case when k.will_remote = 1 and k.ist_remote = 1 then 20
                     when k.region_passt = 1 or (k.ganz_at = 1 and (k.land = 'AT' or k.bundesland is not null))
                     then case when k.ort_quelle in ('impressum', 'firmenbuch_sitz') then 10 else 20 end
                     when k.anzahl_regionen = 0 then 10
                     else 0 end as int) as q_region,
           cast((select max(v.x) from (values
                    (case when datediff(day, k.veroeffentlicht_am, cast(getdate() as date)) <= 3 then 15
                          when datediff(day, k.veroeffentlicht_am, cast(getdate() as date)) <= 7 then 12
                          when datediff(day, k.veroeffentlicht_am, cast(getdate() as date)) <= 14 then 8
                          when datediff(day, k.veroeffentlicht_am, cast(getdate() as date)) <= 30 then 4 else 0 end),
                    (case when datediff(day, cast(getdate() as date), k.frist_am) >= 14 then 15
                          when datediff(day, cast(getdate() as date), k.frist_am) >= 7 then 12
                          when datediff(day, cast(getdate() as date), k.frist_am) >= 0 then 8 end)) v(x)) as int) as q_frische,
           cast(case when k.aus_text > 0 then -15 else 0 end
              + case when k.ziel = 'auftraege' and k.ist_personalvermittlung = 1 and k.lead_typ in ('B1', 'B2', 'C') then -10 else 0 end as int) as q_abzug
    from passend k
),

bewertet as (
    select p.*,
           case when q_thema + q_typ + q_region + q_frische + q_abzug > 100 then 100
                when q_thema + q_typ + q_region + q_frische + q_abzug < 0 then 0
                else q_thema + q_typ + q_region + q_frische + q_abzug end as q_vorscore
    from punkte p
),

dublette as (   -- wie lead_gelegenheiten, je Profil: eine fruehere gleiche Gelegenheit hoechstens 30 Tage davor (Fenster statt Selbst-Join,
    select b.*,       -- damit die Bewertung nur einmal berechnet wird)
           case when datediff(day, lag(b.veroeffentlicht_am) over (partition by b.profil, lower(ltrim(rtrim(b.titel))), coalesce(b.firma_name, '')
                                                                  order by b.veroeffentlicht_am, b.cluster_key), b.veroeffentlicht_am) <= 30
                then 1 else 0 end as q_dublette
    from bewertet b
),

{{ lead_engine_inhalt_cte() }},

geaendert as (
    select c.cluster_key, max(x.dss_load_date) as inhalt_geaendert_am
    from {{ ref('bv_stelle_cluster') }} c
    join inhalt_neu x on x.hk_stelle = c.hk_stelle
    join (select distinct p.cluster_key, x.quelle from {{ ref('bv_profil_treffer') }} p
          join {{ ref('bv_gelegenheit_score') }} x on x.cluster_key = p.cluster_key) b on b.cluster_key = c.cluster_key
    where not (x.q in ('freelancermap', 'vergabe', 'hays') and b.quelle in ('ted', 'freelancer'))
      and not (x.q in ('stepstone', 'derstandard') and b.quelle not in ('stepstone', 'derstandard'))
    group by c.cluster_key
),

{{ lead_engine_gefunden_cte() }}

select
    b.profil,
    b.cluster_key                                                                as gelegenheit_id,
    cast(abs(convert(bigint, hashbytes('MD5', b.cluster_key))) as varchar(20))   as gelegenheit_key,
    cast(coalesce(b.lead_typ, 'B2') as varchar(2))                               as lead_typ,
    b.q_vorscore                                                                 as vorscore,
    b.q_thema                                                                    as p_thema,
    b.q_typ                                                                      as p_typ,
    b.q_region                                                                   as p_region,
    b.q_frische                                                                  as p_frische,
    cast(0 as int)                                                               as p_passung,
    cast(0 as int)                                                               as p_bonus,
    b.q_abzug                                                                    as p_abzug,
    cast(concat_ws(' · ',
        'Thema: ' + left(b.such_themen, 120),
        case when b.ist_remote = 1 then 'remote' else coalesce(nullif(b.region_gruppe, 'unbekannt'), 'Region unbekannt') end,
        case when b.veroeffentlicht_am is not null then
             case when datediff(day, b.veroeffentlicht_am, cast(getdate() as date)) <= 0 then 'heute' else 'vor ' + cast(datediff(day, b.veroeffentlicht_am, cast(getdate() as date)) as varchar(10)) + ' Tagen' end end,
        case when b.lead_typ = 'A3' and b.frist_am is not null then 'Abgabefrist ' + convert(varchar(10), b.frist_am, 104) end,
        case when b.reaktionen is not null then cast(b.reaktionen as varchar(10)) + ' Reaktionen' end,
        case when b.ist_konzern = 1 then 'Konzern' end,
        case when b.ist_personalvermittlung = 1 then 'Personalvermittlung' end,
        case when b.aus_text > 0 then 'Ausschlussbegriff im Text' end) as nvarchar(450))  as begruendung_kurz,
    cast(b.such_themen as nvarchar(4000))                                        as themen,
    b.titel,
    left(b.text, 4000)                                                           as text,
    b.url,
    b.quellen_im_cluster                                                         as quellen,
    b.firma_name,
    case when b.master_firma_bk is not null then convert(varchar(32), hashbytes('MD5', b.master_firma_bk), 2) end as firma_id,
    b.ist_konzern,
    case when b.mitarbeiter is null then null
         when b.mitarbeiter < 20 then 'unter 20'
         when b.mitarbeiter <= 500 then '20-500'
         when b.mitarbeiter <= 2500 then '501-2500'
         else 'ueber 2500' end                                                   as groesse,
    b.mitarbeiter, b.technologien,
    b.ort, b.ort_quelle, b.plz, b.bundesland, b.ist_remote, b.ist_hybrid,
    b.vertragsart, b.veroeffentlicht_am, b.datum_geschaetzt, b.tage_online, b.reaktionen,
    b.budget_text                                                                as budget,
    b.master_firma_bk, b.branche, b.ist_vermittler, b.ist_personalvermittlung, b.erste_sichtung, b.letzte_sichtung,
    cast(b.q_dublette as int)                                                    as ist_dublette,
    g.inhalt_geaendert_am,
    cast(f.gefunden_am as datetime2(6))                                          as gefunden_am,
    cast(getdate() as datetime2(6))                                              as dss_load_date,
    cast('bv_gelegenheit_score' as varchar(50))                                  as dss_record_source
from dublette b
left join geaendert g on g.cluster_key = b.cluster_key
left join gefunden f on f.cluster_key = b.cluster_key
