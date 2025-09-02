{% test source_to_target_range(model, source_table, source_key, source_timestamp, auditlog_table, target_key) %}

-- 1. Get last successful run's highwatermark window
WITH last_run AS (
    SELECT 
           startdate AS start_date,
           enddate   AS end_date
    FROM {{ auditlog_table }}
    WHERE TableName = '{{ model.identifier }}'
      AND Status = 'Completed'
    ORDER BY LoadEndTime DESC
    LIMIT 1
),

-- 2. Source records in that window
source_data AS (
    SELECT {{ source_key }} AS key
    FROM {{ source_table }}
    WHERE {{ source_timestamp }} BETWEEN
          (SELECT start_date FROM last_run)
      AND (SELECT end_date FROM last_run)
),

-- 3. Target records
target_data AS (
    SELECT {{ target_key }} AS key
    FROM {{ model }}
)

-- 4. Any missing rows?
SELECT s.key
FROM source_data s
LEFT JOIN target_data t
    ON s.key = t.key
WHERE t.key IS NULL

{% endtest %}
