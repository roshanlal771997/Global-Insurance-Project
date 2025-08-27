{{ config(
    materialized='incremental',
    schema='stg',
    unique_key='claim_id',
    incremental_strategy='merge',
    post_hook="{{ update_highwatermark('stg_claim', 'claims', 'load_ts') }}"
) }}

WITH highwatermark AS (
    SELECT *
    FROM insurance_dwh.lcf.highwatermark
    WHERE table_name = '{{ this.identifier }}'
),

ranked_claims AS (
    SELECT
        c.claim_id,
        UPPER(TRIM(c.claim_number))           AS claim_number,
        CAST(c.loss_date AS DATE)             AS loss_date,
        CAST(c.settlement_date AS DATE)       AS settlement_date,
        CAST(c.claim_amount AS NUMBER(18,2))  AS claim_amount,
        c.policy_id,
        c.broker_id,
        c.customer_id,
        CAST(c.load_ts AS TIMESTAMP)          AS load_ts,
        ROW_NUMBER() OVER (
            PARTITION BY c.claim_id
            ORDER BY c.load_ts DESC
        ) AS rn
    FROM {{ source('insurance_raw','claims') }} c
    JOIN highwatermark h
      ON c.load_ts >= h.start_date  
),

deduped AS (
    SELECT *
    FROM ranked_claims
    WHERE rn = 1
)

SELECT
    d.claim_id,
    d.claim_number,
    d.loss_date,
    d.settlement_date,
    d.claim_amount,
    d.policy_id,
    d.broker_id,
    d.customer_id,
    d.load_ts,

    -- InsertDate
    {% if is_incremental() %}
        CASE 
            WHEN existing.claim_id IS NOT NULL THEN existing.InsertDate
            ELSE CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ
        END AS InsertDate,
    {% else %}
        CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ AS InsertDate,
    {% endif %}

    -- ActionDate
-- ActionDate
{% if is_incremental() %}
    CASE
         WHEN existing.ActionDate IS NULL  -- new record
              THEN CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ

         WHEN (
              d.claim_number      <> existing.claim_number
              OR d.loss_date      <> existing.loss_date
              OR d.settlement_date<> existing.settlement_date
              OR d.claim_amount   <> existing.claim_amount
              OR d.policy_id      <> existing.policy_id
              OR d.broker_id      <> existing.broker_id
              OR d.customer_id    <> existing.customer_id
         )
         THEN CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ

         ELSE existing.ActionDate
    END
{% else %}
    CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ
{% endif %}
AS ActionDate


FROM deduped d
{% if is_incremental() %}
LEFT JOIN {{ this }} existing
    ON d.claim_id = existing.claim_id
{% endif %}
