-- ============================================================
-- BASIC OVERVIEW
-- ============================================================

-- 1.1 Total transactions and success rate
SELECT 
    COUNT(*) AS total_transactions,
    SUM(CASE WHEN transaction_status = 'SUCCESS' THEN 1 ELSE 0 END) AS successful,
    SUM(CASE WHEN transaction_status = 'FAILED' THEN 1 ELSE 0 END) AS failed,
    ROUND(
        SUM(CASE WHEN transaction_status = 'SUCCESS' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 2
    ) AS success_rate_pct
FROM upi_transactions;


-- 1.2 Total transaction volume by type
SELECT 
    transaction_type,
    COUNT(*) AS total_transactions,
    ROUND(SUM(amount_inr), 2) AS total_amount_inr,
    ROUND(AVG(amount_inr), 2) AS avg_amount_inr
FROM upi_transactions
WHERE transaction_status = 'SUCCESS'
GROUP BY transaction_type
ORDER BY total_amount_inr DESC;


-- 1.3 Top 5 merchant categories by transaction volume
SELECT 
    merchant_category,
    COUNT(*) AS total_transactions,
    ROUND(SUM(amount_inr), 2) AS total_amount_inr
FROM upi_transactions
WHERE transaction_status = 'SUCCESS'
GROUP BY merchant_category
ORDER BY total_transactions DESC
LIMIT 5;


-- ============================================================
-- SECTION 2: REGIONAL ANALYSIS
-- ============================================================

-- 2.1 Transaction volume and amount by state
WITH state_summary AS (
    SELECT 
        sender_state,
        COUNT(*) AS total_transactions,
        ROUND(SUM(amount_inr), 2) AS total_amount_inr,
        ROUND(AVG(amount_inr), 2) AS avg_transaction_inr
    FROM upi_transactions
    WHERE transaction_status = 'SUCCESS'
    GROUP BY sender_state
),
overall AS (
    SELECT SUM(total_transactions) AS grand_total
    FROM state_summary
)
SELECT 
    s.sender_state,
    s.total_transactions,
    s.total_amount_inr,
    s.avg_transaction_inr,
    ROUND(s.total_transactions * 100.0 / o.grand_total, 2) AS pct_of_total
FROM state_summary s, overall o
ORDER BY s.total_transactions DESC;


-- 2.2 Top performing bank per state
WITH bank_state AS (
    SELECT 
        sender_state,
        sender_bank,
        COUNT(*) AS txn_count,
        RANK() OVER (
            PARTITION BY sender_state 
            ORDER BY COUNT(*) DESC
        ) AS bank_rank
    FROM upi_transactions
    WHERE transaction_status = 'SUCCESS'
    GROUP BY sender_state, sender_bank
)
SELECT 
    sender_state,
    sender_bank AS top_bank,
    txn_count
FROM bank_state
WHERE bank_rank = 1
ORDER BY txn_count DESC;


-- ============================================================
-- SECTION 3: SPENDING PATTERN ANALYSIS
-- ============================================================

-- 3.1 Hourly transaction trends (peak hours)
SELECT 
    hour_of_day,
    COUNT(*) AS total_transactions,
    ROUND(SUM(amount_inr), 2) AS total_amount_inr,
    ROUND(AVG(amount_inr), 2) AS avg_amount_inr,
    SUM(COUNT(*)) OVER () AS grand_total,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS pct_of_day
FROM upi_transactions
WHERE transaction_status = 'SUCCESS'
GROUP BY hour_of_day
ORDER BY hour_of_day;


-- 3.2 Weekday vs Weekend spending behaviour
SELECT 
    CASE WHEN is_weekend = 1 THEN 'Weekend' ELSE 'Weekday' END AS day_type,
    COUNT(*) AS total_transactions,
    ROUND(SUM(amount_inr), 2) AS total_amount_inr,
    ROUND(AVG(amount_inr), 2) AS avg_amount_inr
FROM upi_transactions
WHERE transaction_status = 'SUCCESS'
GROUP BY is_weekend
ORDER BY is_weekend;


-- 3.3 Running total of transactions by day of week
WITH daily_summary AS (
    SELECT 
        day_of_week,
        COUNT(*) AS total_transactions,
        ROUND(SUM(amount_inr), 2) AS total_amount
    FROM upi_transactions
    WHERE transaction_status = 'SUCCESS'
    GROUP BY day_of_week
)
SELECT 
    day_of_week,
    total_transactions,
    total_amount,
    SUM(total_transactions) OVER (
        ORDER BY total_transactions DESC
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS running_total
FROM daily_summary
ORDER BY total_transactions DESC;


-- 3.4 Age group spending behaviour
SELECT 
    sender_age_group,
    transaction_type,
    COUNT(*) AS total_transactions,
    ROUND(AVG(amount_inr), 2) AS avg_amount_inr,
    ROUND(SUM(amount_inr), 2) AS total_amount_inr
FROM upi_transactions
WHERE transaction_status = 'SUCCESS'
GROUP BY sender_age_group, transaction_type
ORDER BY sender_age_group, total_amount_inr DESC;


-- ============================================================
-- SECTION 4: FRAUD & ANOMALY DETECTION
-- ============================================================

-- 4.1 Fraud rate by transaction type
SELECT 
    transaction_type,
    COUNT(*) AS total_transactions,
    SUM(fraud_flag) AS fraud_count,
    ROUND(SUM(fraud_flag) * 100.0 / COUNT(*), 2) AS fraud_rate_pct
FROM upi_transactions
GROUP BY transaction_type
ORDER BY fraud_rate_pct DESC;


-- 4.2 Fraud rate by state
SELECT 
    sender_state,
    COUNT(*) AS total_transactions,
    SUM(fraud_flag) AS fraud_count,
    ROUND(SUM(fraud_flag) * 100.0 / COUNT(*), 2) AS fraud_rate_pct
FROM upi_transactions
GROUP BY sender_state
ORDER BY fraud_rate_pct DESC;


-- 4.3 High-risk hours (fraud by hour)
WITH hourly_fraud AS (
    SELECT 
        hour_of_day,
        COUNT(*) AS total_txn,
        SUM(fraud_flag) AS fraud_count,
        ROUND(SUM(fraud_flag) * 100.0 / COUNT(*), 2) AS fraud_rate_pct
    FROM upi_transactions
    GROUP BY hour_of_day
)
SELECT 
    hour_of_day,
    total_txn,
    fraud_count,
    fraud_rate_pct,
    RANK() OVER (ORDER BY fraud_rate_pct DESC) AS risk_rank
FROM hourly_fraud
ORDER BY risk_rank;


-- 4.4 Suspicious high-value transactions (outlier detection)
WITH avg_amounts AS (
    SELECT 
        transaction_type,
        AVG(amount_inr) AS avg_amt,
        STDDEV(amount_inr) AS std_amt
    FROM upi_transactions
    WHERE transaction_status = 'SUCCESS'
    GROUP BY transaction_type
)
SELECT 
    t.transaction_id,
    t.transaction_type,
    t.amount_inr,
    t.sender_state,
    t.sender_bank,
    t.fraud_flag,
    ROUND(a.avg_amt, 2) AS avg_for_type,
    ROUND((t.amount_inr - a.avg_amt) / a.std_amt, 2) AS z_score
FROM upi_transactions t
JOIN avg_amounts a ON t.transaction_type = a.transaction_type
WHERE (t.amount_inr - a.avg_amt) / a.std_amt > 3
ORDER BY z_score DESC
LIMIT 20;


-- ============================================================
-- SECTION 5: BANK PERFORMANCE ANALYSIS
-- ============================================================

-- 5.1 Bank-wise transaction success rate
SELECT 
    sender_bank,
    COUNT(*) AS total_transactions,
    SUM(CASE WHEN transaction_status = 'SUCCESS' THEN 1 ELSE 0 END) AS successful,
    ROUND(
        SUM(CASE WHEN transaction_status = 'SUCCESS' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 2
    ) AS success_rate_pct,
    ROUND(SUM(amount_inr), 2) AS total_volume_inr
FROM upi_transactions
GROUP BY sender_bank
ORDER BY success_rate_pct DESC;


-- 5.2 Month-over-month transaction growth
WITH monthly AS (
    SELECT 
        DATE_TRUNC('month', timestamp) AS txn_month,
        COUNT(*) AS total_transactions,
        ROUND(SUM(amount_inr), 2) AS total_amount
    FROM upi_transactions
    WHERE transaction_status = 'SUCCESS'
    GROUP BY DATE_TRUNC('month', timestamp)
)
SELECT 
    txn_month,
    total_transactions,
    total_amount,
    LAG(total_transactions) OVER (ORDER BY txn_month) AS prev_month_txn,
    ROUND(
        (total_transactions - LAG(total_transactions) OVER (ORDER BY txn_month)) * 100.0 /
        NULLIF(LAG(total_transactions) OVER (ORDER BY txn_month), 0), 2
    ) AS mom_growth_pct
FROM monthly
ORDER BY txn_month;