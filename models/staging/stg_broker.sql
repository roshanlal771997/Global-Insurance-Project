{{ config(
    materialized='incremental',
    schema='stg',
    unique_key='broker_id',
    incremental_strategy='merge',
    pre_hook=[ "{{ auditlog_pre('stg_broker') }}" ],
    post_hook = [
      "{{ auditlog_post('stg_broker') }}",
      "{{ update_highwatermark('stg_broker', 'brokers', 'last_modified_at') }}"
    ]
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
        CAST(b.created_at AS TIMESTAMP_NTZ) AS load_ts,
        CAST(b.last_modified_at AS TIMESTAMP_NTZ) AS source_updated_at ,
        ROW_NUMBER() OVER (
            PARTITION BY b.broker_id
            ORDER BY b.last_modified_at DESC
        ) AS rn
    FROM {{ source('insurance_raw','brokers') }} b
    JOIN highwatermark h
      ON b.LAST_MODIFIED_AT  >= h.start_date
),

deduped AS (
    SELECT *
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
    d.source_updated_at, 

    -- InsertDate: set only for new rows
    CASE
        WHEN existing.broker_id IS NULL THEN CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ
        ELSE existing.InsertDate
    END AS InsertDate,

    -- ActionDate: set only if new or changed
    CASE
        WHEN existing.broker_id IS NULL
             OR d.broker_name <> existing.broker_name
             OR d.email <> existing.email
             OR d.phone <> existing.phone
             OR d.region <> existing.region
        THEN CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ
        ELSE existing.ActionDate
    END AS ActionDate,

    -- Action: 'I' for inserted, 'U' for updated, NULL if no change
    CASE
        WHEN existing.broker_id IS NULL THEN 'I'
        WHEN d.broker_name <> existing.broker_name
             OR d.email <> existing.email
             OR d.phone <> existing.phone
             OR d.region <> existing.region THEN 'U'
        ELSE NULL
    END AS ActionType

FROM deduped d
LEFT JOIN {{ this }} existing
    ON d.broker_id = existing.broker_id
