{{ config(
    materialized='incremental',
    schema='stg',
    unique_key='customer_id',
    incremental_strategy='merge',
    pre_hook=[ "{{ auditlog_pre('stg_customer') }}" ],
    post_hook = [
      "{{ auditlog_post('stg_customer') }}",
      "{{ update_highwatermark('stg_customer', 'customers', 'last_modified_at') }}"
    ]
) }}

WITH highwatermark AS (
    SELECT *
    FROM insurance_dwh.lcf.highwatermark
    WHERE table_name = '{{ this.identifier }}'
),  

ranked_customers AS (
    SELECT
        c.customer_id,
        INITCAP(TRIM(c.first_name)) AS first_name,
        INITCAP(TRIM(c.last_name))  AS last_name,
        c.date_of_birth,
        c.gender,
        c.email,
        c.phone,
        c.address,
        c.city,
        c.country,
        CAST(c.created_at AS TIMESTAMP_NTZ)       AS load_ts,
        CAST(c.last_modified_at AS TIMESTAMP_NTZ) AS source_updated_at,

        ROW_NUMBER() OVER (
            PARTITION BY c.customer_id
            ORDER BY c.last_modified_at DESC
        ) AS rn
    FROM {{ source('insurance_raw','customers') }} c
    JOIN highwatermark h
      ON c.last_modified_at >= h.start_date  
),

deduped AS (
    SELECT *
    FROM ranked_customers
    WHERE rn = 1
)

SELECT
    d.customer_id,
    d.first_name,
    d.last_name,
    d.date_of_birth,
    d.gender,
    d.email,
    d.phone,
    d.address,
    d.city,
    d.country,
    d.load_ts,
    d.source_updated_at,

    -- InsertDate: set only for new rows
    CASE
        WHEN existing.customer_id IS NULL THEN CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ
        ELSE existing.InsertDate
    END AS InsertDate,

    -- ActionDate: set only if new or changed
    CASE
        WHEN existing.customer_id IS NULL
             OR d.first_name     <> existing.first_name
             OR d.last_name      <> existing.last_name
             OR d.date_of_birth  <> existing.date_of_birth
             OR d.gender         <> existing.gender
             OR d.email          <> existing.email
             OR d.phone          <> existing.phone
             OR d.address        <> existing.address
             OR d.city           <> existing.city
             OR d.country        <> existing.country
        THEN CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ
        ELSE existing.ActionDate
    END AS ActionDate,

    -- ActionType: 'I' for inserted, 'U' for updated, NULL if unchanged
    CASE
        WHEN existing.customer_id IS NULL THEN 'I'
        WHEN d.first_name     <> existing.first_name
          OR d.last_name      <> existing.last_name
          OR d.date_of_birth  <> existing.date_of_birth
          OR d.gender         <> existing.gender
          OR d.email          <> existing.email
          OR d.phone          <> existing.phone
          OR d.address        <> existing.address
          OR d.city           <> existing.city
          OR d.country        <> existing.country
        THEN 'U'
        ELSE NULL
    END AS ActionType

FROM deduped d
LEFT JOIN {{ this }} existing
    ON d.customer_id = existing.customer_id
