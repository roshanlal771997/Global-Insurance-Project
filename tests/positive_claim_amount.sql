select *
from {{ ref('stg_claim') }}
where claim_amount <= 0
