select *
from {{ ref('stg_policy') }} p
left join {{ ref('stg_broker') }} b
  on p.broker_id = b.broker_id
where b.broker_id is null