SELECT
        POLICY_Key,
        COUNT(*) AS record_count
    FROM {{ref('stg_policy')}}
    GROUP BY policy_key
    HAVING COUNT(*) > 1