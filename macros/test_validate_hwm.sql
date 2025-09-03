-- macros/validate_hwm.sql
{% test validate_hwm(model, source_timestamp, source_table, auditlog_table) %}

    {% set query %}
        WITH src AS (
            SELECT MAX({{ source_timestamp }}) AS max_src_date
            FROM {{ source_table }}
        ),
        hwm AS (
            SELECT start_date, end_date
            FROM insurance_dwh.lcf.highwatermark
            WHERE Table_Name = '{{ model.name }}'
        ),
        lr AS (
            SELECT StartDate, EndDate
            FROM {{ auditlog_table }}
            WHERE TableName = '{{ model.name }}'
              AND Status = 'Completed'
            QUALIFY ROW_NUMBER() OVER (ORDER BY LoadStartTime DESC) = 1
        )
        SELECT 
            CASE 
                WHEN hwm.End_Date <> '9999-12-31 00:00:00.000' 
                    THEN '❌ Highwatermark End_Date (' || CAST(hwm.End_Date AS STRING) || ') is not equal to 9999-12-31 00:00:00.000'
                WHEN hwm.start_Date < lr.StartDate
                    THEN '❌ Highwater mark StartDate (' || CAST(hwm.Start_Date AS STRING) 
                         || ') is less than previous run Highwatermark StartDate (' || CAST(lr.StartDate  AS STRING) || ')'
                WHEN src.max_src_date = hwm.Start_Date 
                    AND hwm.End_Date = '9999-12-31 00:00:00.000'
                    THEN '✅ Max({{ source_timestamp }}) = ' || CAST(src.max_src_date AS STRING) 
                 || '. So, Highwatermark updated to Start_Date = ' || CAST(hwm.start_date  AS STRING) 
                 || ', End_Date = ' || CAST(hwm.end_date AS STRING)

                ELSE '❌ Validation failed: HWM dates are inconsistent'
            END AS validation_message
        FROM lr, src , hwm
    {% endset %}

    {% set results = run_query(query) %}

    {% if execute %}
        {% set msg = results.columns[0].values()[0] %}
        {{ log(msg, info=True) }}
    {% endif %}

    -- Return 0 rows for PASS, 1 row for FAIL (so dbt test works)
    SELECT *
    FROM ({{ query }}) q
    WHERE validation_message LIKE '❌%'

{% endtest %}
