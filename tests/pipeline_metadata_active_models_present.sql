{% set pipeline = var('gold_pipeline', {}) %}

with expected_models as (
    {% for model_name in pipeline.keys() %}
    select '{{ model_name | replace("'", "''") }}'::varchar as model_name
    {% if not loop.last %}union all{% endif %}
    {% endfor %}
),

active_models as (
    select lower(model_name) as model_name
    from {{ ref('pipeline_metadata') }}
    where is_active = true
)

select
    e.model_name
from expected_models as e
left join active_models as a
    on lower(e.model_name) = a.model_name
where a.model_name is null