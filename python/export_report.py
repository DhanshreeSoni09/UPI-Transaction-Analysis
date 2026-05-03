# ============================================================
# Description: Calls PostgreSQL functions and exports results
#              as CSV files.
# ============================================================

import os
import psycopg2
import pandas as pd
from datetime import datetime
from dotenv import load_dotenv

# ============================================================
# LOAD CONFIG
# ============================================================

load_dotenv()

DB_CONFIG = {
    "host":     os.getenv("DB_HOST", "localhost"),
    "port":     int(os.getenv("DB_PORT", 5432)),
    "database": os.getenv("DB_NAME"),
    "user":     os.getenv("DB_USER", "postgres"),
    "password": os.getenv("DB_PASSWORD"),
}

REPORT_YEAR     = int(os.getenv("REPORT_YEAR", 2024))
REPORT_MONTH    = int(os.getenv("REPORT_MONTH", 6))
FRAUD_THRESHOLD = float(os.getenv("FRAUD_THRESHOLD", 5.0))

OUTPUT_DIR = os.path.join(os.path.dirname(__file__), "..", "output")


# ============================================================
# VALIDATE CONFIG
# ============================================================

def validate_config():
    """Ensure required env variables are set before running."""
    missing = [k for k, v in DB_CONFIG.items() if not v]
    if missing:
        raise EnvironmentError(
            f"Missing required environment variables: {missing}\n"
            "Copy .env.example to .env and fill in your credentials."
        )


# ============================================================
# HELPERS
# ============================================================

def get_connection():
    """Create and return a PostgreSQL connection."""
    return psycopg2.connect(**DB_CONFIG)


def ensure_output_dir():
    """Create output directory if it doesn't exist."""
    os.makedirs(OUTPUT_DIR, exist_ok=True)


def export_csv(df, filename):
    """Export a dataframe to CSV in the output directory."""
    filepath = os.path.join(OUTPUT_DIR, filename)
    df.to_csv(filepath, index=False)
    print(f"  Exported: {filename} ({len(df):,} rows)")
    return filepath


# ============================================================
# FETCH FUNCTIONS — call PostgreSQL functions
# ============================================================

def fetch_monthly_summary(conn):
    print(f"  Fetching monthly summary ({REPORT_YEAR}-{REPORT_MONTH:02d})...")
    return pd.read_sql(
        "SELECT * FROM get_monthly_summary(%s, %s);",
        conn, params=(REPORT_YEAR, REPORT_MONTH)
    )


def fetch_hourly_trends(conn):
    print("  Fetching hourly trends...")
    return pd.read_sql("SELECT * FROM get_hourly_trends();", conn)


def fetch_fraud_report(conn):
    print(f"  Fetching fraud report (threshold={FRAUD_THRESHOLD}%)...")
    return pd.read_sql(
        "SELECT * FROM get_fraud_report(%s);",
        conn, params=(FRAUD_THRESHOLD,)
    )


def fetch_bank_performance(conn):
    print("  Fetching bank performance...")
    return pd.read_sql("SELECT * FROM get_bank_performance();", conn)


# ============================================================
# MAIN
# ============================================================

def main():
    validate_config()
    ensure_output_dir()

    print("\nConnecting to PostgreSQL")
    conn = get_connection()
    print("  Connected!")

    print("\nFetching data from PostgreSQL functions")
    dataframes = {
        "monthly_summary":  fetch_monthly_summary(conn),
        "hourly_trends":    fetch_hourly_trends(conn),
        "fraud_report":     fetch_fraud_report(conn),
        "bank_performance": fetch_bank_performance(conn),
    }
    conn.close()
    print("All data fetched!")

    print("\nExporting to CSV")
    for name, df in dataframes.items():
        export_csv(df, f"{name}.csv")

    print("CSVs exported to /output folder.")


if __name__ == "__main__":
    main()