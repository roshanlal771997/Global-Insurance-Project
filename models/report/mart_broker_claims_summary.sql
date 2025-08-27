{{ config(
    materialized='view',
    schema='rpt'
) }}
select
  b.broker_name,
  count(distinct f.policy_key) as policy_count,
  sum(f.claim_amount)          as total_claim_amount
from {{ ref('fact_claim') }} f
join {{ ref('stg_broker') }} b on f.broker_key = b.broker_id
group by 1