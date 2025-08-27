select *
from {{ ref('stg_customer') }}
where trim(first_name) = '' or trim(last_name) = ''