{#
    Business Vault (virtuell): bv_stelle_merkmale
    Grain: 1 Zeile je hk_stelle (Stelle/Auftrag je Quelle), aktueller Stand.
    Prioritaeten: text: karriere-Detailseite > TheirStack description > freelancer.at > Adzuna > Website-Anzeigenseite > karriere summary;
                  veroeffentlicht_am: karriere (fruehestes je gemeldetes Datum aus Liste und Detailseite, hoechstens die erste Sichtung) > TheirStack date_posted > freelancer norm > freelancer.at > Adzuna created > Website-Anzeigenseite,
                  Fallback erste Sichtung (datum_geschaetzt = 1).
    ist_online: Stelle im juengsten Lauf ihrer Quelle noch gesehen; NULL fuer Adzuna, freelancermap, vergabe, hays, stepstone und derstandard (liefern nur Neues, Fehlen heisst nicht offline).
    Region: Ort -> Bundesland ueber ref_lead_engine__ort_name (PLZ folgt, sobald vorhanden); region_gruppe passt zu den
            Schluesseln im Bereich 'region' der Gewichte (Kärnten, Steiermark, ..., Osttirol, Tirol (= Nordtirol), DACH, unbekannt).
    Land: liegt die Stelle laut Quelle in DE, CH oder LI, wird der Ortsname nicht mit oesterreichischen Orten abgeglichen (gleichnamige Orte); region_gruppe 'DACH'.
    freelancermap: Vertragsart 'freiberuflich' (Arbeitnehmerueberlassung 'befristet'); remote ab 100 % Remote-Anteil, hybrid bei 1-99 %; Eckdaten (Start, Laufzeit, Remote-Anteil)
         stehen vor dem Text. Kein Ersatz-Ort ueber die Firma: sie ist meist der Vermittler, ihr Sitz sagt nichts ueber den Einsatzort.
    vergabe: vergabe_art 'ausschreibung' wie TED (Auftraggeber als firma_name, Vertragsart 'projekt'); 'zuschlag': Firma = Auftragnehmer (Link), Titel mit Vorsatz
         "Zuschlag: ", der Text nennt Auftragnehmer, Auftraggeber, Wert und Laufzeit vor der Beschreibung; 'vorinformation' ohne weitere Ableitung.
    hays: Vertragsart 'freiberuflich', Eckdaten vor dem Text. Vermittler: master_firma_bk NULL (kein Firmen-Lead), kein Ersatz-Ort ueber die Firma.
    stepstone, derstandard: Stellenanzeigen nach den normalen Regeln; stepstone-Text ist die Beschreibung, solange keine Anzeigenseite gelesen ist der Anriss.
         Homeoffice 'ganz' bzw. TELECOMMUTE = remote, sonst Homeoffice = hybrid; derstandard-Mindestgehalt als budget_text (wie das Gehalt von karriere.at).
    firma_norm: normierter Firmenname (bv_firma_same_as) fuer den Portalvergleich in bv_stelle_cluster.
    TED: Auftraggeber (buyer_name) als firma_name, kein Firmen-Link; Vertragsart 'projekt'.
    Ort: hat eine Stelle weder Ort noch PLZ noch Region (und ist nicht remote), dient der Sitz der Firma laut Firmenbuch-Auszug (PLZ, Ort)
         als Ersatz. Kette: Ort der Stelle -> PLZ/Ort aus dem Impressum der Firma (ort_quelle 'impressum') -> Sitz laut Firmenbuch
         (ort_quelle 'firmenbuch_sitz'); das Bundesland kommt dann ueber den Ort oder die PLZ (ref_lead_engine__ort). Beide Ersatzquellen
         zaehlen in p_region nur halb.
    Einsatzort (freelancer.at): steht im Text eine Zeile "Einsatzort: ...", gilt sie vor dem Feld "Ort" der Seite: enthaelt sie "remote", ist die Stelle remote;
         ein bekannter Ort oder ein Bundesland (ref_lead_engine__ort_name, ohne landesweite Angaben) setzt ort (ort_quelle 'einsatzort_text', volle Regionspunkte).
         Wird nichts erkannt, bleibt das Feld "Ort" der Seite.
    website: Text der Anzeigenseite. 'website_jsonld' = Beschreibung aus dem JobPosting. 'website_seite' = Seitentext ab dem Anzeigentitel (erste 20 Zeichen);
         davor stehen Menue und Cookie-Hinweis, die sonst Themen vortaeuschen und die 4.000 Zeichen fuer Mart und KI fuellen. Steht der Titel nicht auf der Seite, bleibt der Text leer.
    Nicht enthalten: Lead-Status.
    Titel: titel_roh wie von der Quelle (Grundlage des Cluster-Schluessels, damit gelegenheit_id stabil bleibt); titel bei Website-Stellen ohne angeklebte Zusaetze,
           bei Ausschreibungen (TED, vergabe) ohne den Vorsatz "<Laender> – <CPV-Bezeichnung> – " (Macro lead_engine_ausschreibung_titel).
    frist: Abgabefrist der Ausschreibung (TED, vergabe), sonst NULL.
    Materialisierung: Tabelle statt View (Business Vault sonst virtuell): die Berechnung (viele Satelliten, Textnormalisierung) wird von
    bv_stelle_thema, bv_stelle_cluster und bv_gelegenheit_score mehrfach gebraucht und waere als View je Abfrage zu teuer.
    Version: 2026-10-26 V1.0 Erste Fassung
    Version: 2026-12-25 V1.8 Website: Text, Datum, Ort und Beschaeftigungsart der Anzeigenseite (sat_stelle__website_detail)
    Version: 2026-12-25 V1.7 nur_profil (Stelle nur ueber Suchprofile 'p-...' gefunden)
    Version: 2026-12-25 V1.6 Quellen hays, stepstone und derstandard, Spalte firma_norm
    Version: 2026-11-04 V1.2 Einsatzort aus dem Text (freelancer.at): Zeile "Einsatzort:" -> remote, bekannter Ort/Bundesland (ort_quelle 'einsatzort_text')
    Version: 2026-12-25 V1.3 karriere.at: fruehestes statt juengstes Datum (Auffrischungen machten alte Anzeigen neu, tage_online und B1 griffen nicht)
    Version: 2026-12-25 V1.5 Quellen freelancermap und vergabe, Land beim Ortsabgleich; Titelbereinigung der Ausschreibungen und frist zusammengefuehrt, vergabe_art
    Version: 2026-12-25 V1.4 Website-Titel von angeklebten Zusaetzen getrennt (titel_roh bleibt), neue Spalte frist
    Version: 2026-12-25 V1.6 Projekte von Hays auf freelancermap ebenfalls ohne Master-Firma (Vermittler)
    Version: 2026-11-03 V1.1 Ortskette (Impressum-PLZ), Ortsnamen-Normalisierung und Alias-Seed (lead_engine_ort_alias)
#}
{{ config(materialized='table', as_columnstore=false, tags=['business_vault']) }}

with sichtung as (
    select hk_stelle, run_id, query_ids, profil_ids, dss_load_date, 'karriere' as q from {{ ref('sat_stelle_sichtung__karriere') }}
    union all select hk_stelle, run_id, query_ids, profil_ids, dss_load_date, 'theirstack' from {{ ref('sat_stelle_sichtung__theirstack') }}
    union all select hk_stelle, run_id, query_ids, profil_ids, dss_load_date, 'website' from {{ ref('sat_stelle_sichtung__website') }}
    union all select hk_stelle, run_id, query_ids, profil_ids, dss_load_date, 'freelancer' from {{ ref('sat_stelle_sichtung__freelancer') }}
    union all select hk_stelle, run_id, query_ids, profil_ids, dss_load_date, 'adzuna' from {{ ref('sat_stelle_sichtung__adzuna') }}
    union all select hk_stelle, run_id, query_ids, profil_ids, dss_load_date, 'ted' from {{ ref('sat_stelle_sichtung__ted') }}
    union all select hk_stelle, run_id, query_ids, profil_ids, dss_load_date, 'freelancermap' from {{ ref('sat_stelle_sichtung__freelancermap') }}
    union all select hk_stelle, run_id, query_ids, profil_ids, dss_load_date, 'vergabe' from {{ ref('sat_stelle_sichtung__vergabe') }}
    union all select hk_stelle, run_id, query_ids, profil_ids, dss_load_date, 'hays' from {{ ref('sat_stelle_sichtung__hays') }}
    union all select hk_stelle, run_id, query_ids, profil_ids, dss_load_date, 'stepstone' from {{ ref('sat_stelle_sichtung__stepstone') }}
    union all select hk_stelle, run_id, query_ids, profil_ids, dss_load_date, 'derstandard' from {{ ref('sat_stelle_sichtung__derstandard') }}
),

sicht as (
    select hk_stelle,
           cast(min(dss_load_date) as date) as erste_sichtung,
           cast(max(dss_load_date) as date) as letzte_sichtung,
           max(run_id) as letzter_run_id,
           max(case when query_ids like '%projektarbeit%' then 1 else 0 end) as aus_projektarbeit,
           max(case when query_ids like '%projekte%' then 1 else 0 end)      as aus_projekte_suche,
           -- nur_profil: saemtliche Sichtungen nennen ausschliesslich Suchprofile 'p-...'; leer/NULL zaehlt als Standardprofil.
           -- Ohne string_split: nach dem Ersetzen aller ',p-' darf kein Komma uebrig sein.
           min(case when profil_ids like 'p-%' and replace(',' + profil_ids, ',p-', '|') not like '%,%' then 1 else 0 end) as nur_profil
    from sichtung
    group by hk_stelle
),

karriere_datum as (   -- karriere.at setzt das Datum bei jeder Auffrischung neu: es zaehlt das frueheste je gemeldete, hoechstens die erste Sichtung
    select x.hk_stelle, case when s.erste_sichtung < min(x.datum) then s.erste_sichtung else min(x.datum) end as veroeffentlicht_am
    from (select hk_stelle, cast(posted_date as date) as datum from {{ ref('sat_stelle__karriere') }}
          union all select hk_stelle, cast(veroeffentlicht_am as date) from {{ ref('sat_stelle__karriere_detail') }}) x
    left join sicht s on s.hk_stelle = x.hk_stelle
    where x.datum is not null
    group by x.hk_stelle, s.erste_sichtung
),

letzter_run_quelle as (
    select h.collision_code, max(s.letzter_run_id) as run_id
    from sicht s join {{ ref('hub_stelle') }} h on h.hk_stelle = s.hk_stelle
    group by h.collision_code
),

link_aktuell as (
    select hk_stelle, hk_firma
    from (select l.hk_stelle, l.hk_firma,
                 row_number() over (partition by l.hk_stelle order by l.dss_load_date desc, l.hk_firma) as rn
          from {{ ref('link_stelle_firma') }} l) x
    where rn = 1
),

fb_sitz as (   -- Ersatz-Ort je Firma (Master-Ebene): erst PLZ/Ort aus dem Impressum der Website, sonst Sitz laut Firmenbuch-Auszug
    select f.hk_firma,
           coalesce(i.plz, m.plz) as plz,
           case when i.plz is not null then i.ort else m.ort end as ort,
           case when i.plz is not null then 'impressum' else 'firmenbuch_sitz' end as quelle
    from {{ ref('bv_firma_same_as') }} f
    left join (select f2.master_firma_bk, min(fb.adresse_plz) as plz, min(fb.adresse_ort) as ort
               from {{ ref('bv_firma_same_as') }} f2
               join {{ ref('sat_firma__firmenbuch') }} fb on fb.hk_firma = f2.hk_firma and fb.dss_is_current = 'Y'
               where fb.adresse_staat = 'AUT' and fb.adresse_plz is not null
               group by f2.master_firma_bk) m on m.master_firma_bk = f.master_firma_bk
    left join (select f3.master_firma_bk, min(im.plz) as plz, min(im.ort) as ort
               from {{ ref('bv_firma_same_as') }} f3
               join {{ ref('sat_firma__impressum') }} im on im.hk_firma = f3.hk_firma and im.dss_is_current = 'Y'
               where im.plz like '[1-9][0-9][0-9][0-9]'      -- oesterreichische PLZ (vierstellig); Impressum-PLZ anderer Laender bleibt aussen vor
                 and exists (select 1 from {{ ref('ref_lead_engine__ort') }} z where z.plz = im.plz)
               group by f3.master_firma_bk) i on i.master_firma_bk = f.master_firma_bk
    where i.plz is not null or m.plz is not null
),

basis as (
    select
        h.hk_stelle, h.collision_code as quelle, h.stelle_bk,
        coalesce(k.title, t.title, w.title, fl.title, az.title, fm.titel,
                 te.titel, hy.titel, ss.titel, ds.titel,
                 case when vg.art = 'zuschlag' then concat('Zuschlag: ', coalesce(vg.titel, 'ohne Titel')) else vg.titel end) as titel,
        coalesce(k.link, t.url, w.url, fl.url, az.url, te.url, fm.url, vg.url, vg.unterlagen_url,
                 hy.url, ss.url, ds.url)                                                        as url,
        case when kd.beschreibung is not null and kd.beschreibung <> '' then kd.beschreibung
             when td.description is not null and td.description <> ''  then td.description
             when te.description is not null and te.description <> ''   then te.description
             when fl.beschreibung is not null and fl.beschreibung <> '' then fl.beschreibung
             when az.description is not null and az.description <> ''   then az.description
             when fm.hk_stelle is not null then fm_text.text
             when vg.hk_stelle is not null then vg_text.text
             when hy.hk_stelle is not null then hy_text.text
             when ss.hk_stelle is not null then coalesce(nullif(ss.beschreibung, ''), nullif(ss.anriss, ''))
             when ds.hk_stelle is not null then nullif(ds.beschreibung, '')
             when wd_text.text is not null then wd_text.text
             else kt.summary end                                                        as text,
        case when kd.beschreibung is not null and kd.beschreibung <> '' then 'karriere_detail'
             when td.description is not null and td.description <> ''  then 'theirstack'
             when te.description is not null and te.description <> ''   then 'ted'
             when fl.beschreibung is not null and fl.beschreibung <> '' then 'freelancer'
             when az.description is not null and az.description <> ''   then 'adzuna'
             when fm.hk_stelle is not null                              then 'freelancermap'
             when vg.hk_stelle is not null                              then 'vergabe'
             when hy.hk_stelle is not null                              then 'hays'
             when ss.hk_stelle is not null                              then 'stepstone'
             when ds.hk_stelle is not null                              then 'derstandard'
             when wd_text.text is not null and wd.text_art = 'jsonld'   then 'website_jsonld'
             when wd_text.text is not null                              then 'website_seite'
             when kt.summary is not null and kt.summary <> ''           then 'karriere_summary' end as text_quelle,
        coalesce(kdt.veroeffentlicht_am, t.date_posted, fd.norm_veroeffentlicht_am, fl.veroeffentlicht_am, az.created_am, te.publication_date, fm.veroeffentlicht_am, vg.veroeffentlicht_am,
                 hy.veroeffentlicht_am, ss.veroeffentlicht_am, ds.veroeffentlicht_am, wd.veroeffentlicht_am) as veroeffentlicht_roh,
        s.erste_sichtung, s.letzte_sichtung,
        td.reposted                                                                     as ist_reposted,
        case when h.collision_code in ('adzuna', 'freelancermap', 'vergabe', 'hays', 'stepstone', 'derstandard') then null
             when s.letzter_run_id = lq.run_id then 1 else 0 end                        as ist_online,
        lower(concat_ws(' ', k.employment_types, kd.employment_type, td.employment_statuses, az.contract_type, az.contract_time,
                        case when h.collision_code = 'freelancer' then 'freiberuflich' end,
                        case when h.collision_code = 'ted' or vg.art in ('ausschreibung', 'vorinformation') then 'projekt' end,
                        case when h.collision_code = 'freelancermap' then case when fm.vertragsart = 'employee_leasing' then 'befristet' else 'freiberuflich' end end,
                        case when h.collision_code = 'hays' then 'freiberuflich' end, ss.vertragsart, ds.vertragsart, wd.employment_type)) as vertrag_roh,
        coalesce(t.is_remote, fd.norm_ist_remote,
                 case when fm.remote_prozent is not null then case when fm.remote_prozent >= 100 then 1 else 0 end else fm.ist_remote end,
                 case when hy.ist_remote = 1 or ss.homeoffice = 'ganz' or ds.ist_remote = 1 then 1 end,
                 case when lower(fl.location) like '%ferne%' or lower(coalesce(k.title, t.title, w.title, fl.title, az.title, fm.titel, hy.titel, ss.titel, ds.titel)) like '%remote%' then 1 end) as ist_remote_roh,
        coalesce(t.is_hybrid, k.is_home_office,
                 case when fm.remote_prozent is not null then case when fm.remote_prozent between 1 and 99 then 1 else 0 end end,
                 case when ss.homeoffice = 'teilweise' or (ds.ist_homeoffice = 1 and coalesce(ds.ist_remote, 0) = 0) then 1 end,
                 case when lower(coalesce(k.title, t.title, w.title, fl.title, az.title, fm.titel, hy.titel, ss.titel, ds.titel)) like '%hybrid%' then 1 end) as ist_hybrid_roh,
        coalesce(oc.ort_stelle, case when oc.ohne_ort = 1 then fs.ort end)                                    as ort_roh,
        case when oc.ort_stelle is null and oc.ohne_ort = 1 and fs.plz is not null then fs.quelle else 'stelle' end as ort_quelle,
        concat_ws(' ', az.location_area, kd.region, ds.region, wd.region)               as location_area,
        coalesce(kd.plz, ds.plz, wd.plz, case when oc.ohne_ort = 1 then fs.plz end)                     as plz_roh,
        coalesce(fd.norm_land, td.country_code, kd.land, case when te.place like '%AUT%' then 'AT' end, fm.land, case when vg.art <> 'zuschlag' then 'AT' end,
                 hy.land, ss.land, ds.land) as land_roh,
        coalesce(k.salary, fl.budget, fm.budget,
                 case when ds.gehalt_min > 0 then concat(N'ab ', format(ds.gehalt_min, 'N0', 'de-DE'), N' EUR', case ds.gehalt_intervall when 'YEARLY' then N' jährlich' when 'MONTHLY' then N' monatlich' end) end,
                 case when vg.art = 'ausschreibung' and vg.wert > 0 then concat(format(vg.wert, 'N0', 'de-DE'), ' ', coalesce(vg.waehrung, 'EUR')) end,
                 case when az.salary_min is not null then concat(cast(cast(az.salary_min as int) as nvarchar(20)), ' - ', cast(cast(az.salary_max as int) as nvarchar(20))) end) as budget_text,
        case when fd.norm_budget_einheit = 'stunde' then fd.norm_budget_min end         as stundensatz_min,
        fd.norm_reaktionen                                                              as reaktionen,
        s.aus_projektarbeit, s.aus_projekte_suche, coalesce(s.nur_profil, 0) as nur_profil, coalesce(te.buyer_name, vg.auftraggeber) as buyer_name,
        coalesce(try_cast(te.deadline_date as date), case when vg.art = 'ausschreibung' then vg.abgabefrist end) as frist,
        vg.art as vergabe_art,
        hy.ist_vermittler as vermittler_quelle,
        la.hk_firma
    from {{ ref('hub_stelle') }} h
    left join sicht s on s.hk_stelle = h.hk_stelle
    left join letzter_run_quelle lq on lq.collision_code = h.collision_code
    left join {{ ref('sat_stelle__karriere') }} k          on k.hk_stelle = h.hk_stelle  and k.dss_is_current = 'Y'
    left join karriere_datum kdt on kdt.hk_stelle = h.hk_stelle
    left join {{ ref('sat_stelle__karriere_text') }} kt    on kt.hk_stelle = h.hk_stelle and kt.dss_is_current = 'Y'
    left join {{ ref('sat_stelle__karriere_detail') }} kd  on kd.hk_stelle = h.hk_stelle and kd.dss_is_current = 'Y'
    left join {{ ref('sat_stelle__theirstack') }} t        on t.hk_stelle = h.hk_stelle  and t.dss_is_current = 'Y'
    left join {{ ref('sat_stelle__theirstack_detail') }} td on td.hk_stelle = h.hk_stelle and td.dss_is_current = 'Y'
    left join {{ ref('sat_stelle__website') }} w           on w.hk_stelle = h.hk_stelle  and w.dss_is_current = 'Y'
    left join {{ ref('sat_stelle__website_detail') }} wd   on wd.hk_stelle = h.hk_stelle and wd.dss_is_current = 'Y'
    left join {{ ref('sat_stelle__freelancer') }} fl       on fl.hk_stelle = h.hk_stelle and fl.dss_is_current = 'Y'
    left join {{ ref('sat_stelle__freelancer_detail') }} fd on fd.hk_stelle = h.hk_stelle and fd.dss_is_current = 'Y'
    left join {{ ref('sat_stelle__adzuna') }} az           on az.hk_stelle = h.hk_stelle and az.dss_is_current = 'Y'
    left join {{ ref('sat_stelle__ted') }} te              on te.hk_stelle = h.hk_stelle and te.dss_is_current = 'Y'
    left join {{ ref('sat_stelle__freelancermap') }} fm    on fm.hk_stelle = h.hk_stelle and fm.dss_is_current = 'Y'
    left join {{ ref('sat_stelle__vergabe') }} vg          on vg.hk_stelle = h.hk_stelle and vg.dss_is_current = 'Y'
    left join {{ ref('sat_stelle__hays') }} hy on hy.hk_stelle = h.hk_stelle and hy.dss_is_current = 'Y'
    left join {{ ref('sat_stelle__stepstone') }} ss on ss.hk_stelle = h.hk_stelle and ss.dss_is_current = 'Y'
    left join {{ ref('sat_stelle__derstandard') }} ds on ds.hk_stelle = h.hk_stelle and ds.dss_is_current = 'Y'
    left join link_aktuell la on la.hk_stelle = h.hk_stelle
    left join fb_sitz fs on fs.hk_firma = la.hk_firma
    outer apply (
        select coalesce(nullif(fd.norm_ort, ''), nullif(az.location_name, ''), nullif(kd.orte_text, ''), nullif(k.locations, ''), nullif(td.short_location, ''),
                        nullif(t.location, ''), nullif(fl.location, ''), nullif(te.buyer_city, ''),
                        nullif(fm.ort, ''), case when vg.art = 'zuschlag' then nullif(vg.firma_ort, '') else nullif(vg.auftraggeber_ort, '') end,
                        nullif(hy.ort, ''), nullif(ss.ort, ''), nullif(ds.ort, ''), wd.ort) as ort_stelle,
               case when coalesce(nullif(fd.norm_ort, ''), nullif(az.location_name, ''), nullif(kd.orte_text, ''), nullif(k.locations, ''), nullif(td.short_location, ''),
                                  nullif(t.location, ''), nullif(fl.location, ''), nullif(te.buyer_city, ''),
                        nullif(fm.ort, ''), case when vg.art = 'zuschlag' then nullif(vg.firma_ort, '') else nullif(vg.auftraggeber_ort, '') end,
                        nullif(hy.ort, ''), nullif(ss.ort, ''), nullif(ds.ort, ''), wd.ort) is null
                         and kd.plz is null and ds.plz is null and wd.plz is null and nullif(concat_ws(' ', az.location_area, kd.region, ds.region, wd.region), '') is null
                         and coalesce(t.is_remote, fd.norm_ist_remote, 0) = 0
                         and h.collision_code not in ('freelancermap', 'hays') then 1 else 0 end as ohne_ort
    ) oc
    outer apply (   -- freelancermap: Eckdaten vor dem Text (NULL-Felder entfallen)
        select concat_ws(char(10) + char(10),
                   nullif(concat_ws(' | ', 'Start: ' + fm.start_text, 'Laufzeit: ' + cast(fm.laufzeit_monate as nvarchar(10)) + ' Monate',
                                    'Remote-Anteil: ' + cast(fm.remote_prozent as nvarchar(10)) + ' %',
                                    case when fm.vertragsart = 'employee_leasing' then N'Arbeitnehmerüberlassung' end,
                                    case when fm.ist_endkunde = 1 then 'direkt vom Endkunden' end,
                                    case when fm.ist_bewerbung_pausiert = 1 then 'Bewerbung derzeit pausiert' end), ''),
                   nullif(fm.beschreibung, '')) as text
        where fm.hk_stelle is not null
    ) fm_text
    outer apply (   -- hays: Eckdaten vor dem Text wie bei freelancermap; die Branche ist die des anonymen Endkunden
        select concat_ws(char(10) + char(10),
                   nullif(concat_ws(' | ', 'Start: ' + hy.start_text, 'Laufzeit: ' + cast(hy.laufzeit_monate as nvarchar(10)) + ' Monate',
                                    'Remote-Anteil: ' + cast(hy.remote_prozent as nvarchar(10)) + ' %', 'Branche: ' + hy.branche), ''),
                   nullif(hy.beschreibung, '')) as text
        where hy.hk_stelle is not null
    ) hy_text
    outer apply (   -- website: Seitentext erst ab dem Anzeigentitel
        select case when wd.text_art = 'jsonld' then wd.beschreibung
                    else substring(wd.beschreibung, nullif(charindex(left(w.title, 20), wd.beschreibung), 0), 15000) end as text
        where wd.hk_stelle is not null
    ) wd_text
    outer apply (   -- vergabe: beim Zuschlag zuerst der Anlass (wer, von wem, wie viel, bis wann), dann die Beschreibung
        select case when vg.art = 'zuschlag'
                    then concat_ws(char(10),
                             N'Öffentlicher Auftrag vergeben an: ' + vg.firma_name,
                             'Auftraggeber: ' + vg.auftraggeber,
                             'Auftragswert: ' + case when vg.wert > 0 then format(vg.wert, 'N0', 'de-DE') end + ' ' + coalesce(vg.waehrung, 'EUR'),
                             'Laufzeit bis: ' + convert(nvarchar(10), vg.laufzeit_ende, 104),
                             'Laufzeit: ' + cast(vg.laufzeit_monate as nvarchar(10)) + ' Monate',
                             nullif(vg.beschreibung, ''))
                    else nullif(vg.beschreibung, '') end as text
        where vg.hk_stelle is not null
    ) vg_text
),

einsatz_name as (   -- bekannte Orte/Bundeslaender (ohne landesweite Angaben); binaerer Vergleich auf kleingeschriebenen Texten (schnell)
    select cast(' ' + n.name_norm + ' ' as nvarchar(300)) collate Latin1_General_BIN2 as pat, n.name_norm, len(n.name_norm) as laenge
    from {{ ref('ref_lead_engine__ort_name') }} n
    where len(n.name_norm) >= 4 and n.bundesland is not null and n.bundesland <> 'mehrere'
),

einsatz_treffer as (
    select e.hk_stelle, n.name_norm, n.laenge,
           charindex(n.pat, cast(e.seg as nvarchar(200)) collate Latin1_General_BIN2) as pos
    from {{ ref('bv_stelle_einsatzort_text') }} e
    cross join einsatz_name n
),

einsatz as (   -- je Auftrag: Remote-Hinweis und der erste erkannte Ort/das erste Bundesland im Einsatzort-Text
    select e.hk_stelle,
           case when e.seg like '% remote %' or e.seg like '% homeoffice %' then 1 else 0 end as ist_remote,
           b.name_norm
    from {{ ref('bv_stelle_einsatzort_text') }} e
    left join (select hk_stelle, name_norm, row_number() over (partition by hk_stelle order by pos, laenge desc) as rn
               from einsatz_treffer where pos > 0) b on b.hk_stelle = e.hk_stelle and b.rn = 1
),

basis2 as (   -- Einsatzort aus dem Text hat Vorrang vor dem Feld "Ort" der Seite
    select b.hk_stelle, b.quelle, b.stelle_bk, b.titel, b.url, b.text, b.text_quelle, b.veroeffentlicht_roh, b.erste_sichtung, b.letzte_sichtung,
           b.ist_reposted, b.ist_online, b.vertrag_roh,
           case when e.ist_remote = 1 then 1 else b.ist_remote_roh end as ist_remote_roh,
           b.ist_hybrid_roh,
           case when e.name_norm is not null then upper(left(e.name_norm, 1)) + substring(e.name_norm, 2, 200) else b.ort_roh end as ort_roh,
           case when e.name_norm is not null then 'einsatzort_text' else b.ort_quelle end as ort_quelle,
           b.location_area,
           case when e.name_norm is not null then null else b.plz_roh end as plz_roh,
           b.land_roh, b.budget_text, b.stundensatz_min, b.reaktionen, b.aus_projektarbeit, b.aus_projekte_suche, b.nur_profil, b.buyer_name, b.frist, b.vergabe_art, b.vermittler_quelle, b.hk_firma
    from basis b
    left join einsatz e on e.hk_stelle = b.hk_stelle
),

ort as (
    select b.*,
           -- Ortsname: Text vor dem ersten Komma/Klammer, klein
           lower(ltrim(rtrim(case when b.ort_roh is null then null
                                  when patindex('%[,(]%', b.ort_roh) > 1 then left(b.ort_roh, patindex('%[,(]%', b.ort_roh) - 1)
                                  else b.ort_roh end))) as ort_name0
    from basis2 b
),

ort_k as (   -- Ortsname normalisieren: "1010 wien" -> "wien", "wien 2. bezirk" -> "wien", ohne Vorsatz (Grossraum/Raum/Naehe/Bezirk) und Zusatz (Stadt/Umgebung)
    select o.*,
           ltrim(rtrim(case when o1.n like 'wien %' then 'wien' else
               replace(replace(replace(case when o1.n like 'großraum %' then substring(o1.n, 10, 200)
                                            when o1.n like 'raum %'      then substring(o1.n, 6, 200)
                                            when o1.n like 'nähe %'      then substring(o1.n, 6, 200)
                                            when o1.n like 'bezirk %'    then substring(o1.n, 8, 200)
                                            else o1.n end, ' und umgebung', ''), ' umgebung', ''), ' stadt', '') end)) as ort_name
    from ort o
    cross apply (select case when o.ort_name0 like '[1-9][0-9][0-9][0-9] %' then ltrim(substring(o.ort_name0, 6, 200)) else o.ort_name0 end as n) o1
),

region as (
    select o.*,
           case when o.land_roh in ('DE', 'CH', 'LI') then null else coalesce(   -- Ausland: kein Abgleich mit oesterreichischen Ortsnamen
               on1.bundesland,
               (select top 1 x.bundesland from (select distinct bundesland from {{ ref('ref_lead_engine__ort') }}) x
                 where o.location_area like '%' + x.bundesland + '%'),
               (select top 1 z.bundesland from {{ ref('ref_lead_engine__ort') }} z where z.plz = o.plz_roh),
               (select top 1 z.bundesland from {{ ref('ref_lead_engine__ort') }} z where z.plz = left(o.ort_name0, 4) and o.ort_name0 like '[1-9][0-9][0-9][0-9] %')) end as bundesland,
           case when o.land_roh in ('DE', 'CH', 'LI') then null else on1.bezirk end as bezirk, coalesce(on1.ist_remote, 0) as ist_remote_ort
    from ort_k o
    left join {{ ref('ref_lead_engine__ort_name') }} on1 on on1.name_norm = o.ort_name
),

firma as (
    select hk_firma, firma_name, name_norm, master_firma_bk from {{ ref('bv_firma_same_as') }}
),

firma_attr as (
    select h.hk_firma,
           coalesce(ft.employee_count,
                    try_cast(left(coalesce(ft.employee_count_range, k.company_size), patindex('%[^0-9]%', coalesce(ft.employee_count_range, k.company_size) + ' ') - 1) as int)) as mitarbeiter,
           ft.industry as branche, ft.is_recruiting_agency as ist_vermittler, fd.technology_names as technologien,
           imp.konzern_hinweis, imp.fremde_jobdomain
    from {{ ref('hub_firma') }} h
    left join {{ ref('sat_firma__theirstack') }} ft on ft.hk_firma = h.hk_firma and ft.dss_is_current = 'Y'
    left join {{ ref('sat_firma__karriere') }} k on k.hk_firma = h.hk_firma and k.dss_is_current = 'Y'
    left join {{ ref('sat_firma__theirstack_detail') }} fd on fd.hk_firma = h.hk_firma and fd.dss_is_current = 'Y'
    left join {{ ref('sat_firma__impressum') }} imp on imp.hk_firma = h.hk_firma and imp.dss_is_current = 'Y'
),

abschluss as (   -- Groessenklasse des juengsten Jahresabschlusses je Master-Firma (ueber alle Firmen des Masters)
    select x.master_firma_bk, x.groessenklasse_code
    from (select f.master_firma_bk, ja.groessenklasse_code,
                 row_number() over (partition by f.master_firma_bk order by ja.stichtag desc, f.hk_firma) as rn
          from {{ ref('bv_firma_same_as') }} f
          join {{ ref('sat_firma__jahresabschluss') }} ja on ja.hk_firma = f.hk_firma and ja.dss_is_current = 'Y') x
    where x.rn = 1
)

select
    r.hk_stelle, r.quelle, r.stelle_bk,
    r.titel                                                                             as titel_roh,
    -- Website-Titel: nach dem Geschlechtszusatz angeklebte Ortsangaben/Beschaeftigungsart abschneiden ("Trainer (m/f/d)AnifFull-time")
    case when r.quelle = 'website'
         then left(tb.t, coalesce((select min(v.x)
                                   from (values (nullif(patindex(N'%/[dxfmw])[A-ZÄÖÜ]%', tb.t collate Latin1_General_BIN2), 0) + 2),
                                                (nullif(patindex(N'%genders)[A-ZÄÖÜ]%', tb.t collate Latin1_General_BIN2), 0) + 7),
                                                (nullif(patindex(N'%gender)[A-ZÄÖÜ]%', tb.t collate Latin1_General_BIN2), 0) + 6)) v(x)), len(tb.t)))
         when r.quelle = 'ted' or (r.quelle = 'vergabe' and r.vergabe_art <> 'zuschlag')
         then {{ lead_engine_ausschreibung_titel('r.titel') }}
         else r.titel end                                                               as titel,
    r.url, r.text, r.text_quelle,
    coalesce(r.veroeffentlicht_roh, r.erste_sichtung)                                   as veroeffentlicht_am,
    case when r.veroeffentlicht_roh is null then 1 else 0 end                           as datum_geschaetzt,
    r.erste_sichtung, r.letzte_sichtung,
    datediff(day, coalesce(r.veroeffentlicht_roh, r.erste_sichtung), r.letzte_sichtung) as tage_online,
    cast(coalesce(r.ist_reposted, 0) as int)                                            as ist_reposted,
    r.ist_online,
    case when r.vertrag_roh like '%prakti%' or r.vertrag_roh like '%intern%'            then 'praktikum'
         when r.vertrag_roh like '%lehr%' or r.vertrag_roh like '%apprentice%'          then 'lehre'
         when r.vertrag_roh like '%freiberuf%' or r.vertrag_roh like '%freelanc%'
              or r.vertrag_roh like '%freie dienst%' or r.vertrag_roh like '%werkvertrag%' or r.vertrag_roh like '%contract%' then 'freiberuflich'
         when r.vertrag_roh like '%projekt%' or r.aus_projektarbeit = 1                 then 'projekt'
         when r.vertrag_roh like '%befrist%' or r.vertrag_roh like '%temporary%' or r.vertrag_roh like '%interim%' or r.vertrag_roh like '%karenz%' then 'befristet'
         when r.vertrag_roh like '%teilzeit%' or r.vertrag_roh like '%part%'            then 'teilzeit'
         when r.vertrag_roh like '%vollzeit%' or r.vertrag_roh like '%full%' or r.vertrag_roh like '%permanent%' then 'fest'
         end                                                                            as vertragsart,
    cast(coalesce(r.ist_remote_roh, nullif(r.ist_remote_ort, 0), 0) as int)                as ist_remote,
    cast(coalesce(r.ist_hybrid_roh, 0) as int)                                          as ist_hybrid,
    r.plz_roh                                                                           as plz,
    r.ort_roh                                                                           as ort,
    r.ort_quelle,
    r.bundesland,
    coalesce(r.land_roh, case when r.bundesland is not null then 'AT' end)              as land,
    case when r.bundesland = 'Kärnten' then 'Kärnten'
         when r.bundesland = 'Steiermark' then 'Steiermark'
         when r.bundesland = 'Salzburg' then 'Salzburg'
         when r.bundesland = 'Tirol' and r.bezirk = 'Lienz' then 'Osttirol'
         when r.bundesland = 'Tirol' then 'Tirol'
         when r.bundesland in ('Oberösterreich', 'Niederösterreich', 'Wien', 'Burgenland', 'Vorarlberg') then r.bundesland
         when coalesce(r.land_roh, '') in ('DE', 'CH', 'LI') then 'DACH'
         else 'unbekannt' end                                                           as region_gruppe,
    -- Hays ist immer der Vermittler (Quelle hays und Projekte von Hays auf freelancermap): keine Master-Firma, damit daraus kein Firmen-Lead,
    -- kein Zweitsignal-Bonus und keine Firmengroesse entsteht
    case when hv.ist_hays = 0 then fm.master_firma_bk end                               as master_firma_bk,
    coalesce(fm.firma_name, r.buyer_name)                                               as firma_name,
    fm.name_norm                                                                        as firma_norm,
    cast(case when hv.ist_hays = 1 then 1 else coalesce(fa.ist_vermittler, r.vermittler_quelle, 0) end as int) as ist_vermittler,
    fa.mitarbeiter, ab.groessenklasse_code, fa.branche, fa.technologien, fa.konzern_hinweis, fa.fremde_jobdomain,
    r.budget_text, r.stundensatz_min, r.reaktionen,
    r.aus_projektarbeit, r.aus_projekte_suche,
    r.frist, r.vergabe_art,
    r.nur_profil
from region r
cross apply (select case when r.quelle = 'website' and r.titel like N'Bildrechte:%Adobe Stock%'
                         then substring(r.titel, charindex(N'Adobe Stock', r.titel) + 11, 2000) else r.titel end as t) tb
left join firma fm on fm.hk_firma = r.hk_firma
cross apply (select case when r.quelle = 'hays' or (r.quelle = 'freelancermap' and (fm.name_norm = 'hays' or fm.name_norm like 'hays %'))
                         then 1 else 0 end as ist_hays) hv
left join firma_attr fa on fa.hk_firma = r.hk_firma
left join abschluss ab on ab.master_firma_bk = fm.master_firma_bk and hv.ist_hays = 0
