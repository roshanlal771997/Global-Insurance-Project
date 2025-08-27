select claim_number, count(*)
from {{ ref('stg_claim') }}
group by claim_number
having count(*) > 1