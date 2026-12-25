{#
    Business Vault (virtuell): bv_stelle_cluster
    Zweck: dieselbe Stelle ueber mehrere Quellen zusammenfassen (Adzuna sammelt auch Anzeigen von karriere.at, Websites usw.).
    Cluster-Schluessel: master_firma_bk (bv_firma_same_as) + normalisierter Titel (klein, ohne (m/w/d)-Varianten, ohne Satzzeichen).
    Stellen ohne bekannte Firma (z. B. freelancer.at) oder ohne Titel bilden ein eigenes Cluster.
    Ausschreibung mit TED-Nummer (vergabe): gleiches Cluster wie die TED-Zeile ('einzeln:ted:<Nummer>'), damit gelegenheit_id, KI-Urteil und Status gelten. Das gilt
         auch, wenn die TED-Zeile (noch) fehlt: kommt sie spaeter dazu, aendert sich die gelegenheit_id nicht.
    freelancermap: dasselbe Projekt steht oft auch auf freelancer.at, dort ohne Firma. Gleicher Titel wie ein freelancer-Auftrag -> dessen Cluster (Lead-Typ A1, gelegenheit_id
         und KI-Urteil bleiben). Verglichen werden die Woerter des normalisierten Titels ohne Fuellwoerter und Zahlen ("1. Senior ...", "//FREELANCE//AUSTRIA"), mindestens 3.
         Woerter ausserhalb der Liste allgemein sind spezifisch: ab 2 darf die Veroeffentlichung 30 Tage auseinanderliegen, bei 1 nur 3 Tage, ohne (z. B. "Senior Data
         Engineer") wird nicht zugeordnet. Mehrere passende Auftraege: der mit dem naechstliegenden Datum, dann der aeltere, dann hk_stelle.
    hays: Projekte eines Vermittlers ohne Master-Firma, je Projekt ein Cluster. Zwillinge nur ueber die Titelregel der Projektportale: freelancer.at (wie oben), sonst ein
         freelancermap-Projekt mit Anbieter Hays; dort uebernimmt der spaeter gesehene den Schluessel des frueheren.
    stepstone, derstandard: dieselbe Anzeige wie in einer bisherigen Quelle, wenn Firmenname (firma_norm) und Vergleichstitel (Macro lead_engine_titel_vergleich: ohne
         " bei <Firma>" und weitere Geschlechtszusaetze) gleich sind -> Schluessel der bisherigen Zeile (gelegenheit_id bleibt). derstandard geht StepStone vor.
         Anonyme Anzeigen bleiben eigene Cluster. Sonst gilt der normale Schluessel.
    Repraesentant: TED und freelancer immer vor ihren Zwillingen (stabil), sonst freelancermap, dann hays (Projekt vor Stellenanzeige), StepStone/derStandard erst nach
         allen bisherigen Quellen, sonst die Stelle mit dem besten Text (laengster Text, dann Quellen-Reihenfolge TheirStack, freelancer, Adzuna, karriere, website).
    Grain: 1 Zeile je hk_stelle mit cluster_key; ist_repraesentant = 1 genau einmal je Cluster.
    Materialisierung: Tabelle (statt View): die Titel-Normalisierung und der Cluster-Schluessel werden von bv_gelegenheit_basis und -score mehrfach
    gebraucht; als View wurde sie je Zeile neu berechnet (quadratisch).
    Laufzeit: Eingang ist bv_stelle_cluster_basis (Titel einmal normalisiert) und die Zwillings-Joins sind als Hash Join vorgegeben. Ohne beides
    berechnet SQL Server die CTE m samt Titel-Normalisierung je Verweis neu und joint verschachtelt (10.000 Stellen: Minuten statt Sekunden).
    Version: 2026-10-26 V1.0 Erste Fassung
    Version: 2026-12-25 V1.1 Zwillinge vergabe/TED und freelancermap/freelancer
    Version: 2026-12-25 V1.2 hays, stepstone, derstandard
    Version: 2026-12-25 V1.3 Eingang bv_stelle_cluster_basis, Hash Joins (nur Laufzeit, Ergebnis unveraendert)
#}
{{ config(materialized='table', as_columnstore=false, tags=['business_vault']) }}

with m as (
    select * from {{ ref('bv_stelle_cluster_basis') }}
),

fuell as (   -- zaehlt beim Titelvergleich der Projektportale nicht: Zusaetze der Anbieter ("//FREELANCE//AUSTRIA", "gesucht") und Bindewoerter
    select w from (values ('freelance'), ('freelancer'), ('freelancing'), ('freiberuflich'), ('freiberuflicher'), ('remote'), ('hybrid'), ('gesucht'), ('austria'), ('österreich'),
                          ('in'), ('innen'), ('für'), ('mit'), ('und'), ('oder'), ('im'), ('am'), ('an'), ('der'), ('die'), ('das'), ('des'), ('von'), ('zur'), ('zum'),
                          ('for'), ('with'), ('and'), ('or'), ('the'), ('of')) v(w)
),

allgemein as (   -- Allerweltswoerter in Projekttiteln: allein damit sind zwei Projekte nicht dasselbe
    select w from (values ('data'), ('daten'), ('big'), ('engineer'), ('engineering'), ('engineers'), ('ingenieur'), ('analyst'), ('analysts'), ('analytics'), ('architect'), ('architekt'), ('architektur'),
                          ('scientist'), ('developer'), ('entwickler'), ('entwicklung'), ('consultant'), ('consulting'), ('berater'), ('beratung'), ('experte'), ('expert'), ('spezialist'),
                          ('specialist'), ('manager'), ('management'), ('lead'), ('leiter'), ('projektleiter'), ('project'), ('projekt'), ('product'), ('owner'), ('business'),
                          ('intelligence'), ('bi'), ('power'), ('powerbi'), ('warehouse'), ('dwh'), ('reporting'), ('software'), ('it'), ('ai'), ('ki'), ('cloud'), ('senior'), ('junior'),
                          ('langfristig'), ('langfristige'), ('langfristiges'), ('zusammenarbeit')) v(w)
),

portal as (   -- Projekte beider Portale mit Vergleichstitel: verschiedene Woerter des Titels, sortiert, ohne Fuellwoerter und reine Zahlen
    select m.hk_stelle, m.quelle, m.stelle_bk, m.veroeffentlicht_am, z.titel_vergleich, z.woerter, z.spezifische
    from m
    cross apply (select string_agg(cast(x.w as nvarchar(max)), ' ') within group (order by x.w) as titel_vergleich,
                        count(*) as woerter, sum(x.spezifisch) as spezifische
                 from (select distinct sp.[value] as w, case when a.w is null then 1 else 0 end as spezifisch
                       from string_split(replace(replace(m.titel_norm, nchar(8211), ' '), nchar(8212), ' '), ' ') sp
                       left join allgemein a on a.w = sp.[value]
                       where sp.[value] like '%[^0-9]%' and not exists (select 1 from fuell f where f.w = sp.[value])) x) z
    where m.quelle in ('freelancer', 'freelancermap', 'hays')
),

fm_zwilling as (   -- je freelancermap- bzw. Hays-Projekt genau ein freelancer-Auftrag
    select x.hk_stelle, x.freelancer_bk
    from (select f.hk_stelle, a.stelle_bk as freelancer_bk,
                 row_number() over (partition by f.hk_stelle
                                    order by abs(datediff(day, a.veroeffentlicht_am, f.veroeffentlicht_am)), a.veroeffentlicht_am, a.hk_stelle) as rn
          from portal f
          inner hash join portal a on a.titel_vergleich = f.titel_vergleich
                       and abs(datediff(day, a.veroeffentlicht_am, f.veroeffentlicht_am)) <= case when f.spezifische >= 2 then 30 else 3 end
          where f.quelle in ('freelancermap', 'hays') and a.quelle = 'freelancer' and f.woerter >= 3 and f.spezifische >= 1) x
    where x.rn = 1
),

hays_fm as (   -- Hays stellt Projekte auch auf freelancermap ein (dort Anbieter Hays): gleiche Titelregel wie oben
    select x.*
    from (select h.hk_stelle as hk_hays, hm.erste_sichtung as hays_seit, f.hk_stelle as hk_fm, fm.erste_sichtung as fm_seit,
                 row_number() over (partition by h.hk_stelle
                                    order by abs(datediff(day, f.veroeffentlicht_am, h.veroeffentlicht_am)), f.veroeffentlicht_am, f.hk_stelle) as rn
          from portal h
          inner hash join m hm on hm.hk_stelle = h.hk_stelle
          inner hash join portal f on f.titel_vergleich = h.titel_vergleich
                       and abs(datediff(day, f.veroeffentlicht_am, h.veroeffentlicht_am)) <= case when h.spezifische >= 2 then 30 else 3 end
          inner hash join m fm on fm.hk_stelle = f.hk_stelle and fm.firma_norm like 'hays%'
          where h.quelle = 'hays' and f.quelle = 'freelancermap' and h.woerter >= 3 and h.spezifische >= 1) x
    where x.rn = 1
),

hays_paar as (   -- der spaeter gesehene Zwilling uebernimmt den Schluessel des frueheren, damit eine bestehende gelegenheit_id bleibt
    select hk_hays as hk_stelle, hk_fm as hk_anker from hays_fm where fm_seit <= hays_seit
    union all
    select hk_fm, min(hk_hays) from hays_fm where hays_seit < fm_seit group by hk_fm
),

anzeige as (   -- Stellenanzeigen mit Firma, deren Firmenname auch auf StepStone/derStandard vorkommt: Vergleichstitel
    select m.hk_stelle, m.quelle, m.veroeffentlicht_am, m.master_firma_bk, m.titel_norm, m.firma_norm,
           {{ lead_engine_titel_vergleich('m.titel_norm', 'm.firma_norm') }} as titel_vergleich,
           case m.quelle when 'karriere' then 1 when 'theirstack' then 2 when 'adzuna' then 3 when 'website' then 4 when 'derstandard' then 5 else 6 end as rang
    from m
    where m.quelle in ('karriere', 'theirstack', 'adzuna', 'website', 'derstandard', 'stepstone')
      and m.master_firma_bk is not null and m.titel_norm <> '' and m.firma_norm <> ''
      and m.firma_norm in (select p.firma_norm from m p where p.quelle in ('derstandard', 'stepstone'))
),

portal_zwilling as (   -- je StepStone-/derStandard-Anzeige die passende Anzeige einer Quelle mit kleinerem Rang: deren Schluessel
    select x.hk_stelle, x.cluster_text
    from (select p.hk_stelle, a.master_firma_bk + '|' + a.titel_norm as cluster_text,
                 row_number() over (partition by p.hk_stelle
                                    order by case when a.master_firma_bk = p.master_firma_bk and a.titel_norm = p.titel_norm then 0 else 1 end,
                                             a.rang, abs(datediff(day, a.veroeffentlicht_am, p.veroeffentlicht_am)), a.hk_stelle) as rn
          from anzeige p
          inner hash join anzeige a on a.firma_norm = p.firma_norm and a.titel_vergleich = p.titel_vergleich and a.rang < p.rang
          where p.quelle in ('derstandard', 'stepstone') and p.titel_vergleich <> '') x
    where x.rn = 1
),

vg_ted as (   -- laufende Ausschreibungen mit TED-Nummer
    select v.hk_stelle, v.ted_nummer
    from {{ ref('sat_stelle__vergabe') }} v
    where v.dss_is_current = 'Y' and v.art = 'ausschreibung' and v.ted_nummer is not null
),

basis_k as (
    select m.*,
           case when vt.ted_nummer is not null then 'einzeln:ted:' + vt.ted_nummer
                when fz.freelancer_bk is not null then 'einzeln:freelancer:' + fz.freelancer_bk
                when pz.cluster_text is not null then pz.cluster_text
                when m.master_firma_bk is not null and m.titel_norm <> ''
                then m.master_firma_bk + '|' + m.titel_norm
                else 'einzeln:' + m.quelle + ':' + m.stelle_bk end as cluster_text
    from m
    left hash join vg_ted vt on vt.hk_stelle = m.hk_stelle
    left hash join fm_zwilling fz on fz.hk_stelle = m.hk_stelle
    left hash join portal_zwilling pz on pz.hk_stelle = m.hk_stelle
),

k as (
    select b.hk_stelle, b.quelle, b.stelle_bk, b.text_laenge, b.titel_norm, coalesce(a.cluster_text, b.cluster_text) as cluster_text
    from basis_k b
    left hash join hays_paar hp on hp.hk_stelle = b.hk_stelle
    left hash join basis_k a on a.hk_stelle = hp.hk_anker
),

r as (
    select k.*,
           convert(char(32), hashbytes('MD5', k.cluster_text), 2) as cluster_key,
           row_number() over (partition by k.cluster_text
                              order by case when k.quelle in ('ted', 'freelancer') then 0 when k.quelle = 'freelancermap' then 1 when k.quelle = 'hays' then 2
                                            when k.quelle in ('stepstone', 'derstandard') then 4 else 3 end,
                                       k.text_laenge desc,
                                       case k.quelle when 'theirstack' then 1 when 'freelancer' then 2 when 'adzuna' then 3
                                                     when 'karriere' then 4 when 'derstandard' then 6 when 'stepstone' then 7 else 5 end,
                                       k.hk_stelle) as rn,
           count(*) over (partition by k.cluster_text) as anzahl_stellen
    from k
),

q as (   -- verschiedene Quellen je Cluster, einmal je Cluster statt je Zeile
    select x.cluster_text, string_agg(x.quelle, ', ') within group (order by x.quelle) as quellen_im_cluster
    from (select distinct cluster_text, quelle from r) x
    group by x.cluster_text
)

select r.hk_stelle, r.cluster_key, case when r.rn = 1 then 1 else 0 end as ist_repraesentant,
       r.anzahl_stellen as anzahl_stellen_im_cluster,
       q.quellen_im_cluster,
       r.titel_norm
from r
inner hash join q on q.cluster_text = r.cluster_text
