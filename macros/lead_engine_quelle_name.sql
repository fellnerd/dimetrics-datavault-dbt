{% macro lead_engine_quelle_name(collision_code) %}
{#- Anzeigename der Lead-Engine-Quelle (Kollisionscode -> Bezeichnung), einheitlich in allen Mart-Objekten.
    Verwendung: {{ lead_engine_quelle_name('h.collision_code') }} AS quelle_name
-#}
CASE {{ collision_code }}
    WHEN 'karriere'   THEN N'karriere.at'
    WHEN 'theirstack' THEN N'TheirStack'
    WHEN 'website'    THEN N'Firmenwebsite'
    WHEN 'freelancer' THEN N'freelancer.at'
    WHEN 'adzuna'     THEN N'Adzuna'
    WHEN 'ted'        THEN N'TED'
    WHEN 'freelancermap' THEN N'freelancermap.de'
    WHEN 'vergabe'    THEN N'Vergabedaten'
    WHEN 'hays'       THEN N'Hays'
    WHEN 'stepstone'  THEN N'StepStone'
    WHEN 'derstandard' THEN N'derStandard Jobs'
    ELSE CAST({{ collision_code }} AS NVARCHAR(255))
END
{%- endmacro %}
