with metadata_text as (
    select
        model_name,
        concat_ws(
            ' ',
            coalesce(to_json(select_columns), ''),
            coalesce(to_json(joins), ''),
            coalesce(to_json(filters), ''),
            coalesce(to_json(group_by_columns), ''),
            coalesce(having_clause, '')
        ) as configured_sql
    from {{ ref('pipeline_metadata') }}
    where is_active = true
)

select
    model_name
from metadata_text
where contains(configured_sql, ';')
   or contains(configured_sql, '--')
   or contains(configured_sql, '/*')
   or contains(configured_sql, '*/')
   or regexp_like(
        configured_sql,
        '(^|[^A-Z_])(DROP|ALTER|TRUNCATE|DELETE|INSERT|UPDATE|MERGE|CALL|GRANT|REVOKE)([^A-Z_]|$)',
        'i'
   )