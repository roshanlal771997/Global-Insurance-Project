{{ config(
    materialized='incremental',
    schema='stg',
    unique_key='policy_key',
    incremental_strategy='merge',
    pre_hook=[ "{{ auditlog_pre('stg_policy') }}" ],
    post_hook = [
      "{{ auditlog_post('stg_policy') }}",
      "{{ update_highwatermark('stg_policy', 'policies', 'last_modified_at') }}"
    ]
) }}

WITH highwatermark AS (
    SELECT *
    FROM insurance_dwh.lcf.highwatermark
    WHERE table_name = '{{ this.identifier }}'
),

ranked_policies AS (
    SELECT
        p.policy_key,
        UPPER(TRIM(p.policy_number))         AS policy_number,
        CAST(p.effective_date AS DATE)       AS effective_date,
        CAST(p.expiry_date AS DATE)          AS expiry_date,
        CAST(p.premium_amount AS NUMBER(18,2)) AS premium_amount,
        p.broker_id,
        p.customer_id,
        CAST(p.load_ts AS TIMESTAMP_NTZ)      AS load_ts,
        CAST(p.last_modified_at AS TIMESTAMP_NTZ) AS source_updated_at,

        ROW_NUMBER() OVER (
            PARTITION BY p.policy_key
            ORDER BY p.last_modified_at DESC
        ) AS rn
    FROM {{ source('insurance_raw','policies') }} p
    JOIN highwatermark h
      ON p.last_modified_at >= h.start_date
),

deduped AS (
    SELECT *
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
    d.source_updated_at,

    -- InsertDate: set only for new rows
    CASE
        WHEN existing.policy_key IS NULL THEN CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ
        ELSE existing.InsertDate
    END AS InsertDate,

    -- ActionDate: set only if new or changed
    CASE
        WHEN existing.policy_key IS NULL
             OR d.policy_number   <> existing.policy_number
             OR d.effective_date  <> existing.effective_date
             OR d.expiry_date     <> existing.expiry_date
             OR d.premium_amount  <> existing.premium_amount
             OR d.broker_id       <> existing.broker_id
             OR d.customer_id     <> existing.customer_id
        THEN CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ
        ELSE existing.ActionDate
    END AS ActionDate,

    -- ActionType: 'I' for inserted, 'U' for updated, NULL if unchanged
    CASE
        WHEN existing.policy_key IS NULL THEN 'I'
        WHEN d.policy_number   <> existing.policy_number
          OR d.effective_date  <> existing.effective_date
          OR d.expiry_date     <> existing.expiry_date
          OR d.premium_amount  <> existing.premium_amount
          OR d.broker_id       <> existing.broker_id
          OR d.customer_id     <> existing.customer_id
        THEN 'U'
        ELSE NULL
    END AS ActionType

FROM deduped d
LEFT JOIN {{ this }} existing
    ON d.policy_key = existing.policy_key
