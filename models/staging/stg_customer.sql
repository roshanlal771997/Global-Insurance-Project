{{ config(
    materialized='incremental',
    schema='stg',
    unique_key='customer_id',
    incremental_strategy='merge',
    post_hook="{{ update_highwatermark('stg_customer', 'customers', 'created_at') }}"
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
        CAST(c.created_at AS timestamp) AS load_ts,
        ROW_NUMBER() OVER (
            PARTITION BY c.customer_id
            ORDER BY c.created_at DESC
        ) AS rn
    FROM {{ source('insurance_raw','customers') }} c
    JOIN highwatermark h
      ON c.created_at >= h.start_date  
),

deduped AS (
    SELECT
        customer_id,
        first_name,
        last_name,
        date_of_birth,
        gender,
        email,
        phone,
        address,
        city,
        country,
        load_ts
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

    -- InsertDate: always set once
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

            WHEN existing.ActionDate IS NOT NULL
             AND (
                d.first_name     <> existing.first_name
                OR d.last_name   <> existing.last_name
                OR d.date_of_birth <> existing.date_of_birth
                OR d.gender      <> existing.gender
                OR d.email       <> existing.email
                OR d.phone       <> existing.phone
                OR d.address     <> existing.address
                OR d.city        <> existing.city
                OR d.country     <> existing.country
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
    ON d.customer_id = existing.customer_id
{% endif %}
