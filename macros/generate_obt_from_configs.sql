{% macro generate_obt_from_configs(configs) %}

    {% if configs | length == 0 %}
        {{ exceptions.raise_compiler_error(
            "The OBT configs list must contain at least one table."
        ) }}
    {% endif %}

    {% set select_state = namespace(first_column=true) %}

    select
    {% for table_config in configs %}
        {% if table_config['columns'] is string %}
            {% if not select_state.first_column %},{% endif %}
            {{ table_config['columns'] }}
            {% set select_state.first_column = false %}
        {% else %}
            {% for column_expression in table_config['columns'] %}
                {% if not select_state.first_column %},{% endif %}
                {{ column_expression }}
                {% set select_state.first_column = false %}
            {% endfor %}
        {% endif %}
    {% endfor %}

    from {{ configs[0]['table'] }} as {{ configs[0]['alias'] }}

    {% for table_config in configs[1:] %}
        {{ table_config.get('join_type', 'inner') | upper }} join
            {{ table_config['table'] }} as {{ table_config['alias'] }}
            on {{ table_config['join_condition'] }}
    {% endfor %}

{% endmacro %}
