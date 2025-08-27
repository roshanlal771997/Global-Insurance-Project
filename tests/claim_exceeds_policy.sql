select c.claim_id, c.claim_amount, p.policy_key, p.premium_amount
from {{ ref('stg_claim') }} c
join {{ ref('stg_policy') }} p
  on c.policy_id = p.policy_key
where c.claim_amount > p.premium_amount