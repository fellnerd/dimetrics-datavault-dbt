{#- Rueckkanal aus dem Board: Im Board bearbeitete Gelegenheiten und gesperrte Firmen duerfen nicht zur KI-Bewertung offen sein.
    Ausnahme: offene Auftraege (grund 'angefordert') gelten trotz Status, aber nie bei gesperrter Firma. -#}
select o.gelegenheit_id, 'bearbeitet: ' + s.status as grund
from {{ ref('lead_ki_offen_v') }} o
join {{ source('steuerung', 'gelegenheit_status') }} s on s.gelegenheit_id = o.gelegenheit_id{{ lead_engine_standard_profil('s', 'gelegenheit_status') }}
where o.grund <> 'angefordert'
  and (s.status in ('kein_fit', 'erledigt', 'beworben', 'kontaktiert')
   or (s.status = 'spaeter' and s.wiedervorlage > cast(getdate() as date)))
union all
select o.gelegenheit_id, 'Firma gesperrt'
from {{ ref('lead_ki_offen_v') }} o
join {{ source('steuerung', 'firma_status') }} f on f.firma_id = o.firma_id
where f.status = 'gesperrt' and (f.gesperrt_bis is null or f.gesperrt_bis >= cast(getdate() as date))
