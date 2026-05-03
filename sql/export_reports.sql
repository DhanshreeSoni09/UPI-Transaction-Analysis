-- ============================================================
-- Monthly Transaction Summary
-- Returns aggregated monthly stats by type, state & category
-- ============================================================

CREATE OR REPLACE FUNCTION get_monthly_summary(
    p_year  INT,
    p_month INT
)
RETURNS TABLE (
    report_month        TEXT,
    transaction_type    VARCHAR,
    sender_state        VARCHAR,
    merchant_category   VARCHAR,
    total_transactions  BIGINT,
    successful_txn      BIGINT,
    failed_txn          BIGINT,
    success_rate_pct    NUMERIC,
    total_amount_inr    NUMERIC,
    avg_amount_inr      NUMERIC,
    fraud_count         BIGINT,
    fraud_rate_pct      NUMERIC
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_start_date TIMESTAMP;
    v_end_date   TIMESTAMP;
BEGIN
    v_start_date := MAKE_DATE(p_year, p_month, 1)::TIMESTAMP;
    v_end_date   := v_start_date + INTERVAL '1 month';

    RETURN QUERY
    SELECT
        TO_CHAR(v_start_date, 'Month YYYY')                                             AS report_month,
        t.transaction_type,
        t.sender_state,
        t.merchant_category,
        COUNT(*)::BIGINT                                                                 AS total_transactions,
        SUM(CASE WHEN t.transaction_status = 'SUCCESS' THEN 1 ELSE 0 END)::BIGINT      AS successful_txn,
        SUM(CASE WHEN t.transaction_status = 'FAILED'  THEN 1 ELSE 0 END)::BIGINT      AS failed_txn,
        ROUND(SUM(CASE WHEN t.transaction_status = 'SUCCESS' THEN 1 ELSE 0 END)
              * 100.0 / NULLIF(COUNT(*), 0), 2)                                         AS success_rate_pct,
        ROUND(SUM(CASE WHEN t.transaction_status = 'SUCCESS'
                       THEN t.amount_inr ELSE 0 END), 2)                                AS total_amount_inr,
        ROUND(AVG(CASE WHEN t.transaction_status = 'SUCCESS'
                       THEN t.amount_inr END), 2)                                       AS avg_amount_inr,
        SUM(t.fraud_flag)::BIGINT                                                        AS fraud_count,
        ROUND(SUM(t.fraud_flag) * 100.0 / NULLIF(COUNT(*), 0), 2)                      AS fraud_rate_pct
    FROM upi_transactions t
    WHERE t.timestamp >= v_start_date
      AND t.timestamp <  v_end_date
    GROUP BY t.transaction_type, t.sender_state, t.merchant_category
    ORDER BY total_amount_inr DESC;
END;
$$;

-- USAGE:
-- SELECT * FROM get_monthly_summary(2024, 6);


-- ============================================================
-- Hourly & Daily Trends
-- Returns transaction volume and amount by hour and day
-- ============================================================

CREATE OR REPLACE FUNCTION get_hourly_trends()
RETURNS TABLE (
    day_of_week         VARCHAR,
    hour_of_day         INT,
    day_type            TEXT,
    total_transactions  BIGINT,
    successful_txn      BIGINT,
    total_amount_inr    NUMERIC,
    avg_amount_inr      NUMERIC,
    fraud_count         BIGINT
)
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT
        t.day_of_week,
        t.hour_of_day,
        CASE WHEN t.is_weekend = 1 THEN 'Weekend' ELSE 'Weekday' END                   AS day_type,
        COUNT(*)::BIGINT                                                                 AS total_transactions,
        SUM(CASE WHEN t.transaction_status = 'SUCCESS' THEN 1 ELSE 0 END)::BIGINT      AS successful_txn,
        ROUND(SUM(CASE WHEN t.transaction_status = 'SUCCESS'
                       THEN t.amount_inr ELSE 0 END), 2)                                AS total_amount_inr,
        ROUND(AVG(CASE WHEN t.transaction_status = 'SUCCESS'
                       THEN t.amount_inr END), 2)                                       AS avg_amount_inr,
        SUM(t.fraud_flag)::BIGINT                                                        AS fraud_count
    FROM upi_transactions t
    GROUP BY t.day_of_week, t.hour_of_day, t.is_weekend
    ORDER BY
        CASE t.day_of_week
            WHEN 'Monday'    THEN 1
            WHEN 'Tuesday'   THEN 2
            WHEN 'Wednesday' THEN 3
            WHEN 'Thursday'  THEN 4
            WHEN 'Friday'    THEN 5
            WHEN 'Saturday'  THEN 6
            WHEN 'Sunday'    THEN 7
        END,
        t.hour_of_day;
END;
$$;

-- USAGE:
-- SELECT * FROM get_hourly_trends();


-- ============================================================
-- Fraud Alert Report
-- Returns fraud metrics with risk classification per segment
-- ============================================================

CREATE OR REPLACE FUNCTION get_fraud_report(
    p_threshold NUMERIC DEFAULT 5.0
)
RETURNS TABLE (
    sender_state        VARCHAR,
    transaction_type    VARCHAR,
    merchant_category   VARCHAR,
    sender_bank         VARCHAR,
    total_transactions  BIGINT,
    fraud_count         BIGINT,
    fraud_rate_pct      NUMERIC,
    fraud_amount_inr    NUMERIC,
    risk_level          TEXT
)
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT
        t.sender_state,
        t.transaction_type,
        t.merchant_category,
        t.sender_bank,
        COUNT(*)::BIGINT                                                                 AS total_transactions,
        SUM(t.fraud_flag)::BIGINT                                                        AS fraud_count,
        ROUND(SUM(t.fraud_flag) * 100.0 / NULLIF(COUNT(*), 0), 2)                      AS fraud_rate_pct,
        ROUND(SUM(CASE WHEN t.fraud_flag = 1 THEN t.amount_inr ELSE 0 END), 2)         AS fraud_amount_inr,
        CASE
            WHEN ROUND(SUM(t.fraud_flag) * 100.0 / NULLIF(COUNT(*), 0), 2) >= 8.0
                THEN 'HIGH RISK'
            WHEN ROUND(SUM(t.fraud_flag) * 100.0 / NULLIF(COUNT(*), 0), 2) >= p_threshold
                THEN 'MEDIUM RISK'
            ELSE 'LOW RISK'
        END                                                                              AS risk_level
    FROM upi_transactions t
    GROUP BY t.sender_state, t.transaction_type, t.merchant_category, t.sender_bank
    ORDER BY fraud_rate_pct DESC;
END;
$$;

-- USAGE:
-- SELECT * FROM get_fraud_report();         -- default 5% threshold
-- SELECT * FROM get_fraud_report(3.0);      -- stricter 3% threshold


-- ============================================================
-- Bank Performance Report
-- Returns month-over-month bank performance with growth %
-- ============================================================

CREATE OR REPLACE FUNCTION get_bank_performance()
RETURNS TABLE (
    month               TEXT,
    sender_bank         VARCHAR,
    total_txn           BIGINT,
    success_count       BIGINT,
    failed_count        BIGINT,
    success_rate_pct    NUMERIC,
    total_amount_inr    NUMERIC,
    fraud_count         BIGINT,
    prev_month_txn      BIGINT,
    mom_growth_pct      NUMERIC
)
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    WITH monthly_bank AS (
        SELECT
            DATE_TRUNC('month', t.timestamp)                                            AS txn_month,
            t.sender_bank,
            COUNT(*)::BIGINT                                                             AS total_txn,
            SUM(CASE WHEN t.transaction_status = 'SUCCESS' THEN 1 ELSE 0 END)::BIGINT  AS success_count,
            ROUND(SUM(CASE WHEN t.transaction_status = 'SUCCESS'
                           THEN t.amount_inr ELSE 0 END), 2)                            AS total_amount_inr,
            SUM(t.fraud_flag)::BIGINT                                                    AS fraud_count
        FROM upi_transactions t
        GROUP BY DATE_TRUNC('month', t.timestamp), t.sender_bank
    )
    SELECT
        TO_CHAR(m.txn_month, 'Mon YYYY')                                                AS month,
        m.sender_bank,
        m.total_txn,
        m.success_count,
        (m.total_txn - m.success_count)                                                 AS failed_count,
        ROUND(m.success_count * 100.0 / NULLIF(m.total_txn, 0), 2)                     AS success_rate_pct,
        m.total_amount_inr,
        m.fraud_count,
        LAG(m.total_txn) OVER (
            PARTITION BY m.sender_bank ORDER BY m.txn_month
        )                                                                                AS prev_month_txn,
        ROUND(
            (m.total_txn - LAG(m.total_txn) OVER (
                PARTITION BY m.sender_bank ORDER BY m.txn_month
            )) * 100.0 / NULLIF(LAG(m.total_txn) OVER (
                PARTITION BY m.sender_bank ORDER BY m.txn_month
            ), 0), 2
        )                                                                                AS mom_growth_pct
    FROM monthly_bank m
    ORDER BY m.txn_month, m.sender_bank;
END;
$$;

-- USAGE:
-- SELECT * FROM get_bank_performance();