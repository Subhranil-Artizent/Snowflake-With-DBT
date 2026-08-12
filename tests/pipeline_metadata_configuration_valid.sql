select
    model_name
from {{ ref('pipeline_metadata') }}
where is_active = true
  and (
      base_model is null
      or trim(base_model) = ''
      or typeof(select_columns) != 'ARRAY'
      or array_size(select_columns) = 0
      or typeof(joins) != 'ARRAY'
      or typeof(filters) != 'ARRAY'
      or typeof(group_by_columns) != 'ARRAY'
  )