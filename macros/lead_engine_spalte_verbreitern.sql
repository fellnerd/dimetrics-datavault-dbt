{% macro lead_engine_spalte_verbreitern(spalte, laenge) %}
{#- Pre-Hook fuer Multi-Source-Hubs und -Links: verbreitert eine varchar-Spalte der bestehenden Tabelle auf mindestens laenge Zeichen.
    Grund: der erste Lauf legt varchar in der Laenge der damaligen Quellcodes an (hub_stelle.collision_code = varchar(10)); ein laengerer Code
    ('freelancermap') passt nicht hinein. Verbreitern aendert nur die Metadaten, keine Daten. Die Nullbarkeit bleibt. Idempotent; ohne Tabelle (Erstanlage) passiert nichts.
    Verwendung: pre_hook=["{{ lead_engine_spalte_verbreitern('collision_code', 50) }}"] -#}
DECLARE @sql_{{ spalte }} NVARCHAR(MAX);
SELECT @sql_{{ spalte }} = CONCAT(N'ALTER TABLE {{ this }} ALTER COLUMN [{{ spalte }}] VARCHAR({{ laenge }}) ', CASE WHEN c.is_nullable = 1 THEN N'NULL' ELSE N'NOT NULL' END)
FROM sys.columns c
JOIN sys.types t ON t.user_type_id = c.user_type_id
WHERE c.object_id = OBJECT_ID('{{ this }}') AND c.name = '{{ spalte }}' AND t.name = 'varchar' AND c.max_length BETWEEN 1 AND {{ laenge - 1 }};
IF @sql_{{ spalte }} IS NOT NULL EXEC sp_executesql @sql_{{ spalte }};
{% endmacro %}
