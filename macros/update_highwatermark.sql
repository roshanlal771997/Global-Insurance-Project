{% macro update_highwatermark(stg_table, raw_table, date_column, reset=false) %}

{% set hw_table = 'INSURANCE_DWH.lcf.highwatermark' %}

create table if not exists {{ hw_table }} (
    table_name string,
    start_date timestamp_ntz,
    end_date timestamp_ntz
);

{% if reset %}
    {% set new_start_date = "TO_TIMESTAMP_NTZ('1900-01-01')" %}
{% else %}
    {% set new_start_date = "(SELECT MAX(" ~ date_column ~ ") FROM " ~ source('insurance_raw', raw_table) ~ ")" %}
{% endif %}

merge into {{ hw_table }} as h
using (
    select '{{ stg_table }}' as table_name, {{ new_start_date }} as start_date
) as s
on h.table_name = s.table_name
when matched then update set
    h.start_date = s.start_date,
    h.end_date   = TO_TIMESTAMP_NTZ('9999-12-31')
when not matched then insert (table_name, start_date, end_date)
values (s.table_name, s.start_date, TO_TIMESTAMP_NTZ('9999-12-31'));

{% endmacro %}
