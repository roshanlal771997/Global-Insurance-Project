select *
from {{ ref('stg_claim') }}
where settlement_date < loss_date
