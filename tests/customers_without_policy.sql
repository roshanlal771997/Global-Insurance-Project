select cu.customer_id
from {{ ref('stg_customer') }} cu
left join {{ ref('stg_policy') }} p
  on cu.customer_id = p.customer_id
where p.policy_key is null