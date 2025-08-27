select *
from {{ ref('stg_claim') }}
where datediff(day, loss_date, load_ts) > 30