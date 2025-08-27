select
    b.broker_id,
    b.broker_name,
    b.created_at
from {{ source('insurance_raw','brokers') }} b
left join {{ ref('stg_broker') }} s
    on b.broker_id = s.broker_id
where s.broker_id is null
order by b.created_at desc;