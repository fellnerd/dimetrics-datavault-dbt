{#- Gegenprobe zu lead_ki_offen_rueckkanal: Jede unbewertete Gelegenheit ab Vorscore 40 ohne Eintrag im Board muss offen sein.
    Faengt Filter, die versehentlich alles verwerfen (NULL-Logik); eine leere Liste besteht sonst jeden anderen Test. -#}
select g.gelegenheit_id
from {{ ref('lead_gelegenheiten') }} g
left join {{ source('steuerung', 'gelegenheit_status') }} gs on gs.gelegenheit_id = g.gelegenheit_id{{ lead_engine_standard_profil('gs', 'gelegenheit_status') }}
left join {{ source('steuerung', 'firma_status') }} fs on fs.firma_id = g.firma_id
left join {{ lead_engine_ki_urteile() }} k on k.gelegenheit_id = g.gelegenheit_id
left join {{ ref('lead_ki_offen_v') }} o on o.gelegenheit_id = g.gelegenheit_id
where (g.vorscore >= 40 or g.leitung_art = 'daten') and g.ist_dublette = 0 and coalesce(g.status, '') not in ('kein fit', 'erledigt')
  and k.gelegenheit_id is null and gs.gelegenheit_id is null and fs.firma_id is null
  and o.gelegenheit_id is null
