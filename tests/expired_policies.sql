select *
from {{ ref('stg_policy') }}
where expiry_date < current_date