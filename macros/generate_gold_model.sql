{% macro generate_gold_model(model_name) %}

    {% set metadata = load_gold_model_metadata(model_name) %}
    {% set columns = metadata.get('select_columns', []) %}

    select
    {% for column in columns %}
        {{ column['expression'] }}
        {% if column.get('alias') %} as {{ column['alias'] }}{% endif %}
        {% if not loop.last %},{% endif %}
    {% endfor %}
    from {{ ref(metadata['base_model']) }} as {{ metadata.get('base_alias', 'base') }}

    {% for join in metadata.get('joins', []) %}
        {{ join.get('type', 'left') | upper }} join
            {{ ref(join['model']) }} as {{ join['alias'] }}
            on {{ join['condition'] }}
    {% endfor %}

    {% if metadata.get('filters') %}
        where
        {% for filter_condition in metadata['filters'] %}
            {{ filter_condition }}
            {% if not loop.last %}and{% endif %}
        {% endfor %}
    {% endif %}

    {% if metadata.get('group_by') %}
        group by
        {% for group_expression in metadata['group_by'] %}
            {{ group_expression }}
            {% if not loop.last %},{% endif %}
        {% endfor %}
    {% endif %}

    {% if metadata.get('having') %}
        having {{ metadata['having'] }}
    {% endif %}

{% endmacro %}