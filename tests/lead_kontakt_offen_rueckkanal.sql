{#- Gesperrte Firmen, abgelehnte Leads und frisch durchsuchte Firmen duerfen nicht in den Arbeitslisten der Kontakt-Jobs stehen. -#}
with gesperrt as (
    select firma_id
    from {{ source('steuerung', 'firma_status') }}
    where status = 'gesperrt' and (gesperrt_bis is null or gesperrt_bis >= cast(getdate() as date))
)
select o.firma_id as schluessel, 'Firma gesperrt' as grund
from {{ ref('lead_kontakt_offen_v') }} o
join gesperrt g on g.firma_id = o.firma_id
union all
select o.firma_id, 'Lead abgelehnt oder erledigt'
from {{ ref('lead_kontakt_offen_v') }} o
join {{ source('steuerung', 'gelegenheit_status') }} s on s.gelegenheit_id = o.gelegenheit_id
where s.status in ('kein_fit', 'erledigt')
union all
select o.firma_id, 'in den letzten 30 Tagen durchsucht'
from {{ ref('lead_kontakt_offen_v') }} o
join {{ source('steuerung', 'kontakt_suche') }} s on s.firma_id = o.firma_id
where s.gesucht_am >= dateadd(day, -30, sysutcdatetime())
union all
select o.kontakt_id, 'Kontakt bei gesperrter Firma'
from {{ ref('lead_kontakt_bewertung_offen_v') }} o
join gesperrt g on g.firma_id = o.firma_id
