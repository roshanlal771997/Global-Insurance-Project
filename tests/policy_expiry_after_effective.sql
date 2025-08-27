select *
from {{ ref('stg_policy') }}
where expiry_date < effective_date