select *
from {{ ref('stg_policy') }}
where effective_date > current_date