{#- karriere.at: Das Veroeffentlichungsdatum darf nie nach der ersten Sichtung liegen (Auffrischungen setzen es auf der Seite neu). -#}
select hk_stelle, veroeffentlicht_am, erste_sichtung
from {{ ref('bv_stelle_merkmale') }}
where quelle = 'karriere' and veroeffentlicht_am > erste_sichtung
