CREATE TABLE upi_transactions (
    transaction_id VARCHAR(20),
    timestamp TIMESTAMP,
    transaction_type VARCHAR(20),
    merchant_category VARCHAR(30),
    amount_inr DECIMAL(12,2),
    transaction_status VARCHAR(10),
    sender_age_group VARCHAR(10),
    receiver_age_group VARCHAR(10),
    sender_state VARCHAR(30),
    sender_bank VARCHAR(20),
    receiver_bank VARCHAR(20),
    device_type VARCHAR(10),
    network_type VARCHAR(10),
    fraud_flag INT,
    hour_of_day INT,
    day_of_week VARCHAR(10),
    is_weekend INT
);