select *
from {{ ref('stg_claim') }}
where loss_date > current_date