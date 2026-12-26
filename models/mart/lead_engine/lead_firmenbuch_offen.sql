{#
    Mart (Tabelle, Tageslauf): lead_firmenbuch_offen
    Grain: 1 Zeile je Quell-Firma (quelle, bk) einer Firma aus lead_firmen ohne angezeigte Firmenbuchnummer.
    Zweck: Nachschlageliste des Sammlers: auch Firmen aus StepStone, derStandard, freelancermap und Vergabedaten, die sein Firmenregister
           nicht kennt. Gesucht wird je firma_id einmal, das Ergebnis gilt fuer alle Quell-Firmen (sonst zerfiele die Firma).
    Reihenfolge (rang): 1 = Firma mit KI-Urteil A, 2 = B, 3 = uebrige.
    fn_bekannt: Nummer aus dem Impressum (oder aus dem Master 'fn:'); dann entfaellt die Suche, der Sammler holt direkt den Auszug.
    Wartezeit nach einem Versuch (je Firma): kein_treffer 90 Tage, unsicher und wahrscheinlich 60 Tage (nur ohne bekannte Nummer),
           sicher 30 Tage (bis die Nummer im Vault steht).
    Bestaetigungen aus dem Board stehen nicht darin, die liest der Sammler direkt aus steuerung.firmenbuch_zuordnung.
    Quellen: lead_firmenbuch_quelle, lead_firmen, lead_firmen_v (KI-Urteil)
    Version: 2026-12-26 V1.0 Initialversion
#}
{{ config(materialized='table', as_columnstore=false, tags=['report']) }}

with q as (
    select q.*,
           max(coalesce(q.fn_impressum, q.fn_master)) over (partition by q.firma_id)   as fn_bekannt
    from {{ ref('lead_firmenbuch_quelle') }} q
    join {{ ref('lead_firmen') }} f on f.firma_id = q.firma_id
    where coalesce(f.fn, '') = ''
),

versuch as (   -- juengster Versuch je Firma, ueber alle Quell-Firmen
    select x.firma_id, x.letzter_versuch, x.letzte_qualitaet
    from (select q.firma_id, q.letzter_versuch, q.letzte_qualitaet,
                 row_number() over (partition by q.firma_id order by q.letzter_versuch_um desc, q.letzter_versuch desc, q.quelle, q.bk) as rn
          from q
          where q.letzter_versuch is not null) x
    where x.rn = 1
)

select
    q.firma_id, q.firma_name, q.quelle, q.bk, q.standort, q.fn_bekannt,
    v.letzter_versuch, v.letzte_qualitaet,
    case fv.ki_einstufung_beste when 'A' then 1 when 'B' then 2 else 3 end              as rang,
    cast(getdate() as datetime2(6))                                                     as dss_load_date,
    cast('lead_firmenbuch_quelle' as varchar(50))                                       as dss_record_source
from q
left join versuch v on v.firma_id = q.firma_id
left join {{ ref('lead_firmen_v') }} fv on fv.firma_id = q.firma_id
where q.bk <> '-1'
  and len(concat(q.quelle, ':', q.bk)) <= 100      -- laengere Schluessel kann der Abgleich nicht zurueckgeben
  and case
        when v.letzte_qualitaet = 'sicher' and v.letzter_versuch > dateadd(day, -30, cast(getdate() as date)) then 1
        when q.fn_bekannt is null and v.letzte_qualitaet = 'kein_treffer' and v.letzter_versuch > dateadd(day, -90, cast(getdate() as date)) then 1
        when q.fn_bekannt is null and v.letzte_qualitaet in ('unsicher', 'wahrscheinlich') and v.letzter_versuch > dateadd(day, -60, cast(getdate() as date)) then 1
        else 0 end = 0
