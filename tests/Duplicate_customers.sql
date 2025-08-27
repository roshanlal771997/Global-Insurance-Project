-- tests/Duplicate_customers.sql

WITH duplicates AS (
    SELECT
        customer_id,
        COUNT(*) AS record_count
    FROM {{ ref('stg_customer') }}
    GROUP BY customer_id
    HAVING COUNT(*) > 1
)

SELECT *
FROM duplicates
