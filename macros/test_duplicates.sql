{% test duplicates(model, column_name) %}
with duplicates as (
    select
        {{ column_name }},
        count(*) as record_count
    from {{ model }}
    group by {{ column_name }}
    having count(*) > 1
)
select *
from duplicates
{% endtest %}