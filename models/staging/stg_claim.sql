{{ config(
    materialized='incremental',
    schema='stg',
    unique_key='claim_id',
    incremental_strategy='merge',
    pre_hook=[ "{{ auditlog_pre('stg_claim') }}" ],
    post_hook = [
      "{{ auditlog_post('stg_claim') }}",
      "{{ update_highwatermark('stg_claim', 'claims', 'last_modified_at') }}"
    ]
) }}

WITH highwatermark AS (
    SELECT *
    FROM insurance_dwh.lcf.highwatermark
    WHERE table_name = '{{ this.identifier }}'
),

ranked_claims AS (
    SELECT
        c.claim_id,
        UPPER(TRIM(c.claim_number))              AS claim_number,
        CAST(c.loss_date AS DATE)                AS loss_date,
        CAST(c.settlement_date AS DATE)          AS settlement_date,
        CAST(c.claim_amount AS NUMBER(18,2))     AS claim_amount,
        c.policy_id,
        c.broker_id,
        c.customer_id,
        CAST(c.load_ts AS TIMESTAMP_NTZ)      AS load_ts,
        CAST(c.last_modified_at AS TIMESTAMP_NTZ) AS source_updated_at,

        ROW_NUMBER() OVER (
            PARTITION BY c.claim_id
            ORDER BY c.last_modified_at DESC
        ) AS rn
    FROM {{ source('insurance_raw','claims') }} c
    JOIN highwatermark h
      ON c.last_modified_at >= h.start_date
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
    d.source_updated_at,

    -- InsertDate: set only for new rows
    CASE
        WHEN existing.claim_id IS NULL THEN CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ
        ELSE existing.InsertDate
    END AS InsertDate,

    -- ActionDate: set only if new or changed
    CASE
        WHEN existing.claim_id IS NULL
             OR d.claim_number    <> existing.claim_number
             OR d.loss_date       <> existing.loss_date
             OR d.settlement_date <> existing.settlement_date
             OR d.claim_amount    <> existing.claim_amount
             OR d.policy_id       <> existing.policy_id
             OR d.broker_id       <> existing.broker_id
             OR d.customer_id     <> existing.customer_id
        THEN CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ
        ELSE existing.ActionDate
    END AS ActionDate,

    -- ActionType: 'I' for inserted, 'U' for updated, NULL if unchanged
    CASE
        WHEN existing.claim_id IS NULL THEN 'I'
        WHEN d.claim_number    <> existing.claim_number
          OR d.loss_date       <> existing.loss_date
          OR d.settlement_date <> existing.settlement_date
          OR d.claim_amount    <> existing.claim_amount
          OR d.policy_id       <> existing.policy_id
          OR d.broker_id       <> existing.broker_id
          OR d.customer_id     <> existing.customer_id
        THEN 'U'
        ELSE NULL
    END AS ActionType

FROM deduped d
LEFT JOIN {{ this }} existing
    ON d.claim_id = existing.claim_id
