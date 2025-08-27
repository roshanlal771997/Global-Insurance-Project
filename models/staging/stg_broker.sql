{{ config(
    materialized='incremental',
    schema='stg',
    unique_key='broker_id',
    incremental_strategy='merge',
    post_hook="{{ update_highwatermark('stg_broker', 'brokers', 'created_at') }}"
) }}

WITH highwatermark AS (
    SELECT *
    FROM insurance_dwh.lcf.highwatermark
    WHERE table_name = '{{ this.identifier }}'
),

ranked_brokers AS (
    SELECT
        b.broker_id,
        INITCAP(TRIM(b.broker_name)) AS broker_name,
        b.email,
        b.phone,
        b.region,
        CAST(b.created_at AS timestamp) AS load_ts,
        ROW_NUMBER() OVER (
            PARTITION BY b.broker_id
            ORDER BY b.created_at DESC
        ) AS rn
    FROM {{ source('insurance_raw','brokers') }} b
    JOIN highwatermark h
      ON b.created_at >= h.start_date
),

deduped AS (
    SELECT
        broker_id,
        broker_name,
        email,
        phone,
        region,
        load_ts
    FROM ranked_brokers
    WHERE rn = 1
)

SELECT
    d.broker_id,
    d.broker_name,
    d.email,
    d.phone,
    d.region,
    d.load_ts,

    -- InsertDate: always set once
    {% if is_incremental() %}
        COALESCE(existing.InsertDate, CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ) AS InsertDate,
    {% else %}
        CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ AS InsertDate,
    {% endif %}

    -- ActionDate: update only if values change
    {% if is_incremental() %}
        CASE
            WHEN existing.ActionDate IS NULL THEN CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ
            WHEN existing.ActionDate IS NOT NULL
             AND (
                d.broker_name <> existing.broker_name
                OR d.email   <> existing.email
                OR d.phone   <> existing.phone
                OR d.region  <> existing.region
                OR d.load_ts <> existing.load_ts
             )
            THEN CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ
            ELSE existing.ActionDate
        END AS ActionDate
    {% else %}
        CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ AS ActionDate
    {% endif %}

FROM deduped d

{% if is_incremental() %}
LEFT JOIN {{ this }} existing
    ON d.broker_id = existing.broker_id
{% endif %}
