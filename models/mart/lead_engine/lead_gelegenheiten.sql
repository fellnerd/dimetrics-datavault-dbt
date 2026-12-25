{#
    Mart (Tabelle, Tageslauf): lead_gelegenheiten
    Grain: 1 Zeile je Gelegenheit (Cluster derselben Stelle aus mehreren Quellen; Repraesentant mit dem besten Text), veroeffentlicht oder
           zuletzt gesehen in den letzten 30 Tagen, ohne ausgeschlossene (Festanstellung ueber Vermittler, Sperrliste, Lead-Status, abgelaufene Ausschreibungen, ...).
           Ausschreibungen (A3) mit offener Abgabefrist bleiben auch laenger als 30 Tage.
    Zweck: materialisierte Grundlage der publizierten Views lead_gelegenheiten_v (plus KI-Urteil live) und lead_ki_offen_v. Die Views allein waren
           fuer den MCP (Data API builder) zu langsam. Alle Spalten wie bisher in lead_gelegenheiten_v, ohne ki_*.
    Zusaetzlich (nicht in den Views): master_firma_bk, firma_id (Verbindung zu lead_firmen) und inhalt_geaendert_am (juengste echte Aenderung von
           Titel, Text, Ort, Vertrag, Budget oder Frist bzw. neue Quelle; Grundlage fuer 'geaendert' in lead_ki_offen_v).
    Zusaetzlich: ist_personalvermittlung (Merkmal der Firma/des Textes, Seed lead_engine_regel) und ist_dublette (1 = gleicher Titel vom gleichen Auftraggeber, innerhalb
           von 30 Tagen schon frueher veroeffentlicht; lead_ki_offen_v zeigt nur die erste).
    Schluessel: gelegenheit_id (char(32)); PK-Index, dazu Index auf vorscore absteigend.
    Quellen: bv_gelegenheit_score, bv_stelle_cluster, Stellen-Satelliten
    Version: 2026-11-04 V1.0 Aus lead_gelegenheiten_v (V1.0) als Tabelle materialisiert
    Version: 2026-11-04 V1.1 ist_personalvermittlung, ist_dublette
    Version: 2026-12-25 V1.3 Quellen freelancermap und vergabe, offene Ausschreibungen ueber 30 Tage hinaus. Der Fingerabdruck liest weiter die Satelliten: die
                          Titelbereinigung in bv_stelle_merkmale macht alte Leads nicht 'geaendert'
    Version: 2026-12-25 V1.4 Quellen hays, stepstone und derstandard im Fingerabdruck
    Version: 2026-12-25 V1.2 inhalt_geaendert_am ueber Inhalts-Fingerabdruck statt Ladezeit (445 von 512 Wiederholungsurteilen waren unnoetig)
#}
{{ config(materialized='table', as_columnstore=false, tags=['report'],
          post_hook=["{{ lead_engine_tabelle_schluessel('gelegenheit_id', 'char(32)', 'vorscore', 1) }}", "{{ lead_engine_tabelle_schluessel('gelegenheit_id', 'char(32)', 'vorscore', 2) }}", "{{ lead_engine_tabelle_schluessel('gelegenheit_id', 'char(32)', 'vorscore', 3) }}"]) }}

with s as (
    select x.*
    from {{ ref('bv_gelegenheit_score') }} x
    where x.ausgeschlossen = 0
      and (x.veroeffentlicht_am >= dateadd(day, -30, cast(getdate() as date))
           or x.letzte_sichtung >= dateadd(day, -30, cast(getdate() as date))
           or (x.lead_typ = 'A3' and x.frist_am >= cast(getdate() as date)))
),

dublette as (   -- gleicher Titel (klein, getrimmt) und gleicher Auftraggeber, Veroeffentlichung innerhalb von 30 Tagen: nur die fruehere zaehlt
    select a.cluster_key
    from s a
    where exists (select 1 from s b
                  where b.cluster_key <> a.cluster_key
                    and lower(ltrim(rtrim(b.titel))) = lower(ltrim(rtrim(a.titel)))
                    and coalesce(b.firma_name, '') = coalesce(a.firma_name, '')
                    and abs(datediff(day, b.veroeffentlicht_am, a.veroeffentlicht_am)) <= 30
                    and (b.veroeffentlicht_am < a.veroeffentlicht_am
                         or (b.veroeffentlicht_am = a.veroeffentlicht_am and b.cluster_key < a.cluster_key)))
),

inhalt as (   -- Fingerabdruck dessen, was fuer das KI-Urteil zaehlt (Titel, Text, Ort, Vertrag, Budget, Frist); Datum, Gehalt, Links und Zaehler fehlen bewusst
    select hk_stelle, dss_load_date, 'karriere' as q, hashbytes('SHA2_256', concat_ws('|', coalesce(cast(title as nvarchar(max)), ''), coalesce(cast(employment_types as nvarchar(max)), ''), coalesce(cast(locations as nvarchar(max)), ''))) as h from {{ ref('sat_stelle__karriere') }}
    union all select hk_stelle, dss_load_date, 'karriere_text' as q, hashbytes('SHA2_256', coalesce(summary, '')) as h from {{ ref('sat_stelle__karriere_text') }}
    union all select hk_stelle, dss_load_date, 'karriere_detail' as q, hashbytes('SHA2_256', concat_ws('|', coalesce(cast(beschreibung as nvarchar(max)), ''), coalesce(cast(employment_type as nvarchar(max)), ''), coalesce(cast(orte_text as nvarchar(max)), ''))) as h from {{ ref('sat_stelle__karriere_detail') }}
    union all select hk_stelle, dss_load_date, 'theirstack' as q, hashbytes('SHA2_256', concat_ws('|', coalesce(cast(title as nvarchar(max)), ''), coalesce(cast(location as nvarchar(max)), ''), coalesce(cast(is_remote as nvarchar(max)), ''), coalesce(cast(is_hybrid as nvarchar(max)), ''))) as h from {{ ref('sat_stelle__theirstack') }}
    union all select hk_stelle, dss_load_date, 'theirstack_detail' as q, hashbytes('SHA2_256', concat_ws('|', coalesce(cast(description as nvarchar(max)), ''), coalesce(cast(employment_statuses as nvarchar(max)), ''))) as h from {{ ref('sat_stelle__theirstack_detail') }}
    union all select hk_stelle, dss_load_date, 'freelancer' as q, hashbytes('SHA2_256', concat_ws('|', coalesce(cast(title as nvarchar(max)), ''), coalesce(cast(beschreibung as nvarchar(max)), ''), coalesce(cast(budget as nvarchar(max)), ''), coalesce(cast(location as nvarchar(max)), ''))) as h from {{ ref('sat_stelle__freelancer') }}
    union all select hk_stelle, dss_load_date, 'freelancer_detail' as q, hashbytes('SHA2_256', concat_ws('|', coalesce(cast(norm_ort as nvarchar(max)), ''), coalesce(cast(norm_ist_remote as nvarchar(max)), ''), coalesce(cast(norm_budget_min as nvarchar(max)), ''), coalesce(cast(norm_budget_max as nvarchar(max)), ''))) as h from {{ ref('sat_stelle__freelancer_detail') }}
    union all select hk_stelle, dss_load_date, 'adzuna' as q, hashbytes('SHA2_256', concat_ws('|', coalesce(cast(title as nvarchar(max)), ''), coalesce(cast(description as nvarchar(max)), ''), coalesce(cast(location_name as nvarchar(max)), ''), coalesce(cast(contract_type as nvarchar(max)), ''))) as h from {{ ref('sat_stelle__adzuna') }}
    union all select hk_stelle, dss_load_date, 'website' as q, hashbytes('SHA2_256', coalesce(title, '')) as h from {{ ref('sat_stelle__website') }}
    union all select hk_stelle, dss_load_date, 'ted' as q, hashbytes('SHA2_256', concat_ws('|', coalesce(cast(titel as nvarchar(max)), ''), coalesce(cast(description as nvarchar(max)), ''), coalesce(cast(deadline_date as nvarchar(max)), ''))) as h from {{ ref('sat_stelle__ted') }}
    union all select hk_stelle, dss_load_date, 'freelancermap' as q, hashbytes('SHA2_256', concat_ws('|', coalesce(cast(titel as nvarchar(max)), ''), coalesce(cast(beschreibung as nvarchar(max)), ''), coalesce(cast(ort as nvarchar(max)), ''), coalesce(cast(land as nvarchar(max)), ''), coalesce(cast(remote_prozent as nvarchar(max)), ''), coalesce(cast(vertragsart as nvarchar(max)), ''), coalesce(cast(budget as nvarchar(max)), ''))) as h from {{ ref('sat_stelle__freelancermap') }}
    union all select hk_stelle, dss_load_date, 'vergabe' as q, hashbytes('SHA2_256', concat_ws('|', coalesce(cast(titel as nvarchar(max)), ''), coalesce(cast(beschreibung as nvarchar(max)), ''), coalesce(cast(abgabefrist as nvarchar(max)), ''), coalesce(cast(wert as nvarchar(max)), ''), coalesce(cast(laufzeit_ende as nvarchar(max)), ''))) as h from {{ ref('sat_stelle__vergabe') }}
    union all select hk_stelle, dss_load_date, 'hays' as q, hashbytes('SHA2_256', concat_ws('|', coalesce(cast(titel as nvarchar(max)), ''), coalesce(cast(beschreibung as nvarchar(max)), ''), coalesce(cast(ort as nvarchar(max)), ''), coalesce(cast(land as nvarchar(max)), ''), coalesce(cast(remote_prozent as nvarchar(max)), ''), coalesce(cast(vertragsart as nvarchar(max)), ''))) as h from {{ ref('sat_stelle__hays') }}
    -- stepstone: ohne Anriss, er haengt vom Suchbegriff ab
    union all select hk_stelle, dss_load_date, 'stepstone' as q, hashbytes('SHA2_256', concat_ws('|', coalesce(cast(titel as nvarchar(max)), ''), coalesce(cast(beschreibung as nvarchar(max)), ''), coalesce(cast(ort as nvarchar(max)), ''), coalesce(cast(homeoffice as nvarchar(max)), ''), coalesce(cast(vertragsart as nvarchar(max)), ''))) as h from {{ ref('sat_stelle__stepstone') }}
    union all select hk_stelle, dss_load_date, 'derstandard' as q, hashbytes('SHA2_256', concat_ws('|', coalesce(cast(titel as nvarchar(max)), ''), coalesce(cast(beschreibung as nvarchar(max)), ''), coalesce(cast(ort as nvarchar(max)), ''), coalesce(cast(ist_homeoffice as nvarchar(max)), ''), coalesce(cast(vertragsart as nvarchar(max)), ''), coalesce(cast(gehalt_min as nvarchar(max)), ''))) as h from {{ ref('sat_stelle__derstandard') }}
),

inhalt_neu as (   -- erste Zeile je Stelle und Satellit oder geaenderter Fingerabdruck
    select x.hk_stelle, x.dss_load_date, x.q
    from (select i.*, lag(i.h) over (partition by i.hk_stelle, i.q order by i.dss_load_date) as h_vorher from inhalt i) x
    where x.h_vorher is null or x.h <> x.h_vorher
),

geaendert as (
    select c.cluster_key, max(x.dss_load_date) as inhalt_geaendert_am
    from {{ ref('bv_stelle_cluster') }} c
    join inhalt_neu x on x.hk_stelle = c.hk_stelle
    join s on s.cluster_key = c.cluster_key
    -- Zwilling einer TED- oder freelancer-Zeile: Titel und Text der Gelegenheit bleiben, also keine neue KI-Bewertung
    where not (x.q in ('freelancermap', 'vergabe', 'hays') and s.quelle in ('ted', 'freelancer'))
      -- StepStone/derStandard als Zwilling einer bisherigen Quelle: der Lead zeigt weiter deren Zeile
      and not (x.q in ('stepstone', 'derstandard') and s.quelle not in ('stepstone', 'derstandard'))
    group by c.cluster_key
)

select
    s.cluster_key                                                                as gelegenheit_id,
    cast(abs(convert(bigint, hashbytes('MD5', s.cluster_key))) as varchar(20))   as gelegenheit_key,
    s.lead_typ, s.vorscore,
    s.p_thema, s.p_typ, s.p_region, s.p_frische, s.p_passung, s.p_bonus, s.p_abzug,
    s.begruendung_kurz, s.themen,
    s.titel,
    left(s.text, 4000)                                                           as text,
    s.url,
    s.quellen_im_cluster                                                         as quellen,
    s.firma_name, s.ist_konzern,
    case when s.mitarbeiter is null then null
         when s.mitarbeiter < 20 then 'unter 20'
         when s.mitarbeiter <= 500 then '20-500'
         when s.mitarbeiter <= 2500 then '501-2500'
         else 'ueber 2500' end                                                   as groesse,
    s.mitarbeiter, s.technologien,
    s.ort, s.ort_quelle, s.plz, s.bundesland, s.ist_remote, s.ist_hybrid,
    s.vertragsart, s.veroeffentlicht_am, s.datum_geschaetzt, s.tage_online, s.reaktionen,
    s.budget_text                                                                as budget,
    s.status, s.status_am,
    s.master_firma_bk,
    case when s.master_firma_bk is not null then convert(varchar(32), hashbytes('MD5', s.master_firma_bk), 2) end as firma_id,
    g.inhalt_geaendert_am,
    s.ist_personalvermittlung,
    cast(case when d.cluster_key is not null then 1 else 0 end as int)         as ist_dublette,
    cast(getdate() as datetime2(6))                                              as dss_load_date,
    cast('bv_gelegenheit_score' as varchar(50))                                  as dss_record_source
from s
left join geaendert g on g.cluster_key = s.cluster_key
left join dublette d on d.cluster_key = s.cluster_key
