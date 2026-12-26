{#
    Mart (Tabelle, Tageslauf): lead_firmenbuch_quelle
    Grain: 1 Zeile je Quell-Firma (hub_firma: quelle = collision_code, bk = firma_bk) mit der heutigen firma_id der Master-Firma.
    Zweck: Der Sammler (Repo lead-engine) uebersetzt damit die im Board bestaetigten Firmenbuchnummern (steuerung.firmenbuch_zuordnung, je
           firma_id) in Quell-Firmen. fn_* zeigen, welche Nummer der Vault je Quell-Firma schon kennt: Weicht eine Bestaetigung davon ab,
           uebernimmt der Sammler sie nicht (Jahresabschluss, Veraenderungen und Funktionstraeger der alten Nummer blieben an der Firma haengen).
    Enthaelt alle Firmen, nicht nur die mit aktuellen Gelegenheiten: Bestaetigt wird auch zu Firmen anderer Suchprofile.
    Spalten: letzter_versuch / letzte_qualitaet = juengster Firmenbuch-Abgleich des Sammlers zu dieser Quell-Firma.
    Quellen: bv_firma_same_as, lead_firmen, dim_firma, sat_firma__firmenbuch, sat_firma__impressum, sat_firma__vergabe,
             base_lead_engine__firmenbuch_zuordnung
    Version: 2026-12-26 V1.0 Initialversion
#}
{{ config(materialized='table', as_columnstore=false, tags=['report']) }}

with versuch as (   -- juengster Abgleich je Quell-Firma
    select x.firma_quelle, x.firma_bk, x.fetched_at, x.qualitaet
    from (select z.firma_quelle, z.firma_bk, z.fetched_at, z.qualitaet,
                 row_number() over (partition by z.firma_quelle, z.firma_bk order by z.run_id desc) as rn
          from {{ ref('base_lead_engine__firmenbuch_zuordnung') }} z) x
    where x.rn = 1
)

select
    -- dieselbe firma_id wie lead_firmen; Firmen ohne aktuelle Gelegenheit bekommen sie nach derselben Regel
    coalesce(lf.firma_id, convert(varchar(32), hashbytes('MD5', f.master_firma_bk), 2))   as firma_id,
    cast(coalesce(lf.firma_name, f.firma_name) as nvarchar(500))                          as firma_name,
    f.collision_code                                                                      as quelle,
    f.firma_bk                                                                            as bk,
    d.hauptsitz                                                                           as standort,
    fb.fn                                                                                 as fn_zuordnung,
    {{ lead_engine_fn_norm('imp.fn') }}                                                   as fn_impressum,
    {{ lead_engine_fn_norm('vg.firmenbuchnummer') }}                                      as fn_vergabe,
    case when f.master_firma_bk like 'fn:%' then substring(f.master_firma_bk, 4, 30) end  as fn_master,
    try_cast(v.fetched_at as date)                                                        as letzter_versuch,
    try_cast(v.fetched_at as datetime2(6))                                                as letzter_versuch_um,
    v.qualitaet                                                                           as letzte_qualitaet,
    cast(getdate() as datetime2(6))                                                       as dss_load_date,
    cast('bv_firma_same_as' as varchar(50))                                               as dss_record_source
from {{ ref('bv_firma_same_as') }} f
left join {{ ref('lead_firmen') }} lf on lf.master_firma_bk = f.master_firma_bk
left join {{ ref('dim_firma') }} d on d.firma_id = cast(f.firma_bk as nvarchar(255)) and d.quelle_code = f.collision_code
left join {{ ref('sat_firma__firmenbuch') }} fb on fb.hk_firma = f.hk_firma and fb.dss_is_current = 'Y'
left join {{ ref('sat_firma__impressum') }} imp on imp.hk_firma = f.hk_firma and imp.dss_is_current = 'Y'
left join {{ ref('sat_firma__vergabe') }} vg on vg.hk_firma = f.hk_firma and vg.dss_is_current = 'Y'
left join versuch v on v.firma_quelle = f.collision_code and v.firma_bk = f.firma_bk
