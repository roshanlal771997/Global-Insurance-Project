-- tests/broker_multiple_customers_same_policy.sql

WITH policy_customer_map AS (
    SELECT
        policy_key,
        broker_id,
        customer_id
    FROM {{ ref('stg_policy') }}
)

SELECT
    broker_id,
    policy_key,
    COUNT(DISTINCT customer_id) AS distinct_customers
FROM policy_customer_map
GROUP BY broker_id, policy_key
HAVING COUNT(DISTINCT customer_id) > 1
