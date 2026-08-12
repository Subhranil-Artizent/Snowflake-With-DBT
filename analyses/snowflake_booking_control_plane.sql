/*
  Snowflake-native operational control plane.

  dbt models do not own triggers or procedural cursors. Use a stream as the
  change-capture equivalent of a trigger, and Snowflake Scripting for the
  cursor/IF/ELSE loop. Deploy this through a controlled post-dbt migration.
*/

create or replace stream {{ target.database }}.{{ target.schema }}.booking_operations_stream
    on table {{ ref('fact_booking_operations') }}
    append_only = false;

create or replace procedure {{ target.database }}.{{ target.schema }}.reconcile_booking_operations()
returns variant
language sql
execute as owner
as
$$
declare
    v_processed number default 0;
    v_valid number default 0;
    v_rejected number default 0;
    v_status varchar default 'SUCCEEDED';
    c_changes cursor for
        select booking_id, quality_status, gross_amount
        from {{ target.database }}.{{ target.schema }}.booking_operations_stream
        where metadata$action = 'INSERT'
        order by booking_id;
begin
    for r in c_changes do
        v_processed := v_processed + 1;

        if (r.quality_status = 'VALID' and coalesce(r.gross_amount, 0) >= 0) then
            v_valid := v_valid + 1;
        else
            v_rejected := v_rejected + 1;
        end if;
    end for;

    if (v_rejected = 0) then
        v_status := 'SUCCEEDED';
    elseif (v_valid > 0) then
        v_status := 'PARTIAL';
    else
        v_status := 'FAILED';
    end if;

    return object_construct(
        'status', v_status,
        'processed', v_processed,
        'valid', v_valid,
        'rejected', v_rejected,
        'completed_at', current_timestamp()
    );
end;
$$;

create or replace task {{ target.database }}.{{ target.schema }}.task_reconcile_booking_operations
    warehouse = {{ var('snowflake_control_warehouse', 'AIRBNB_WH') }}
    schedule = 'USING CRON 0 * * * * UTC'
    when system$stream_has_data('{{ target.database }}.{{ target.schema }}.BOOKING_OPERATIONS_STREAM')
as
    call {{ target.database }}.{{ target.schema }}.reconcile_booking_operations();

-- Enable only after validating the procedure and task ownership.
-- alter task {{ target.database }}.{{ target.schema }}.task_reconcile_booking_operations resume;
