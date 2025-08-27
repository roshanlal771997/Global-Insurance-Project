{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- if custom_schema_name in ['src','stg','lcf','dbo','rpt'] -%}
        {{ return(custom_schema_name | upper) }}
    {%- endif -%}
{%- endmacro %}
