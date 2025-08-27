{{ config(
    materialized='incremental',
    schema='stg',
    unique_key='policy_key',
    incremental_strategy='merge',
    post_hook="{{ update_highwatermark('stg_policy', 'policies', 'load_ts') }}"
) }}

WITH highwatermark AS (
    SELECT *
    FROM insurance_dwh.lcf.highwatermark
    WHERE table_name = '{{ this.identifier }}'
),

ranked_policies AS (
    SELECT
        p.policy_key,
        UPPER(TRIM(p.policy_number)) AS policy_number,
        CAST(p.effective_date AS date) AS effective_date,
        CAST(p.expiry_date AS date) AS expiry_date,
        p.premium_amount::number(18,2) AS premium_amount,
        p.broker_id,
        p.customer_id,
        CAST(p.load_ts AS timestamp) AS load_ts,
        ROW_NUMBER() OVER (
            PARTITION BY p.policy_key
            ORDER BY p.load_ts DESC
        ) AS rn
    FROM {{ source('insurance_raw','policies') }} p
    JOIN highwatermark h
      ON p.load_ts >= h.start_date
    
),

deduped AS (
    SELECT
        policy_key,
        policy_number,
        effective_date,
        expiry_date,
        premium_amount,
        broker_id,
        customer_id,
        load_ts
    FROM ranked_policies
    WHERE rn = 1
)

SELECT
    d.policy_key,
    d.policy_number,
    d.effective_date,
    d.expiry_date,
    d.premium_amount,
    d.broker_id,
    d.customer_id,
    d.load_ts,

    -- InsertDate: set once
    {% if is_incremental() %}
        COALESCE(existing.InsertDate, CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ ) AS InsertDate,
    {% else %}
        CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ  AS InsertDate,
    {% endif %}

    -- ActionDate: update only if values change
    {% if is_incremental() %}
        CASE
            WHEN existing.ActionDate IS NULL  -- new record
            THEN CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ

            WHEN existing.policy_key IS NOT NULL
             AND (
                d.policy_number   <> existing.policy_number
                OR d.effective_date <> existing.effective_date
                OR d.expiry_date   <> existing.expiry_date
                OR d.premium_amount <> existing.premium_amount
                OR d.broker_id     <> existing.broker_id
                OR d.customer_id   <> existing.customer_id
             )
            THEN CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ
            ELSE existing.ActionDate
        END AS ActionDate
    {% else %}
        CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ  AS ActionDate
    {% endif %}

FROM deduped d

{% if is_incremental() %}
LEFT JOIN {{ this }} existing
    ON d.policy_key = existing.policy_key
{% endif %}
