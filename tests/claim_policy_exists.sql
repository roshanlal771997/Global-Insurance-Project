select *
from {{ ref('stg_claim') }} c
left join {{ ref('stg_policy') }} p
  on c.policy_id = p.policy_key
  where p.policy_key is null