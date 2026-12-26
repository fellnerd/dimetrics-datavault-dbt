{#- Gegenprobe zu lead_engine_leitung_art mit echten Anzeigentiteln: jede Zeile ist ein Fehler. -#}
with beispiele as (
    select * from (values
        (N'Leitung Business Platforms & Data Engineering (all genders)', N'KELAG', 0, 'daten'),
        (N'Data Team Lead (m/w/d)', N'NÖM AG', 0, 'daten'),
        (N'Head of Shop Management & Data & Analytics (f/m/x)', N'woom GmbH', 0, 'daten'),
        (N'Leitung Informationstechnologie / Head of IT', N'Salzburger Flughafen GmbH', 0, 'it'),
        (N'Gruppenleitung IT (w/m/d)', N'Beispiel GmbH', 0, 'it'),
        (N'Leiter:in der Gruppe Digitalisierung und Innovation', N'Holding Graz', 0, 'it'),
        (N'Leitung IT & Datenschutz', N'Beispiel GmbH', 0, 'it'),
        (N'CIO (m/w/d)', N'Beispiel GmbH', 0, 'it'),
        (N'Chief Information Officer (m/w/d)', N'Beispiel GmbH', 0, 'it'),
        (N'Leitung IT Datenbanken (m/w/d)', N'Beispiel GmbH', 0, 'it'),
        (N'Head of Database Administration', N'Beispiel GmbH', 0, null),
        (N'Technischer IT-Projektleiter / IT Project Manager (m/w/d) – ERP, Infrastruktur & AI', N'starlim und sterner', 0, null),
        (N'Gebietsverkaufsleiter AT (w/m/d) für IT-Infrastrukturlösungen', N'HAPEKO Österreich GmbH', 0, null),
        (N'Head of IT-Controlling (m/w/d)', N'STRABAG SE', 0, null),
        (N'Head of IT Services & Support (m/w/d)', N'Beispiel GmbH', 0, null),
        (N'Teamlead Business Intelligence & Reporting (d/w/m)', N'LPdigital Personalberatung', 1, null),
        (N'IT Bereichsleitung (m/w/d)', N'ISG Personalmanagement GmbH', 0, null),
        (N'Leitung Rechenzentrum / Data Center', N'Beispiel GmbH', 0, null),
        (N'Senior Data Engineer (m/w/d)', N'Beispiel GmbH', 0, null),
        (N'Teamleitung Bilanzbuchhaltung', N'Beispiel GmbH', 0, null)
    ) v(titel, firma_name, ist_vermittler, erwartet)
),

geprueft as (
    select b.titel, b.erwartet, {{ lead_engine_leitung_art('n.titel_n', 'b.firma_name', 'b.ist_vermittler') }} as leitung_art
    from beispiele b
    cross apply (select {{ lead_engine_text_norm('b.titel') }} as titel_n) n
)

select titel, erwartet, leitung_art
from geprueft
where coalesce(leitung_art, '-') <> coalesce(erwartet, '-')
