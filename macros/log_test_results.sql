{% macro log_test_results(results) %}
  {% for res in results %}
    INSERT INTO stg.TestResults (
        TestName, 
        Status, 
        FailureMessage, 
        FailCount, 
        ExecutedAt
    )
    VALUES (
        '{{ res.node.name }}',
        '{{ "pass" if res.status == "pass" else "fail" }}',
        {% if res.status != "pass" %}
            '{{ res.message | replace("'", "''") }}'
        {% else %}
            NULL
        {% endif %},
        {% if res.status != "pass" %}
            {{ res.failures }}
        {% else %}
            0
        {% endif %},
        CONVERT_TIMEZONE('Asia/Kolkata', CURRENT_TIMESTAMP())::TIMESTAMP_NTZ
    );
  {% endfor %}
{% endmacro %}
