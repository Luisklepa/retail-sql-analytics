#!/usr/bin/env python3
"""
retail-sql-analytics | Superstore Excel Loader
Loads superstore.xls/xlsx into PostgreSQL staging table.
Idempotent: truncates staging before load.
Uses DATABASE_URL env var for connection.
"""

import os
import sys
from pathlib import Path

import pandas as pd
from sqlalchemy import create_engine, text

# Column mapping: Excel header -> staging column (snake_case)
COLUMN_MAP = {
    "row id": "row_id",
    "order id": "order_id",
    "order date": "order_date",
    "ship date": "ship_date",
    "ship mode": "ship_mode",
    "customer id": "customer_id",
    "customer name": "customer_name",
    "segment": "segment",
    "country": "country",
    "city": "city",
    "state": "state",
    "postal code": "postal_code",
    "region": "region",
    "product id": "product_id",
    "category": "category",
    "sub-category": "sub_category",
    "sub category": "sub_category",
    "product name": "product_name",
    "sales": "sales",
    "quantity": "quantity",
    "discount": "discount",
    "profit": "profit",
}


def find_superstore_file() -> Path:
    """Locate superstore.xls or superstore.xlsx in project root."""
    root = Path(__file__).resolve().parent.parent
    for name in (
        "superstore.xls", "superstore.xlsx",
        "Superstore - Copy.xls", "Superstore - Copy.xlsx",
        "Sample - Superstore.xls", "Sample - Superstore.xlsx",
    ):
        p = root / name
        if p.exists():
            return p
    raise FileNotFoundError(
        f"No Superstore file found. Place superstore.xls or superstore.xlsx in: {root}"
    )


def load_excel(path: Path) -> pd.DataFrame:
    """Read Excel and normalize columns."""
    # Try 'Orders' sheet first (Superstore structure), else first sheet
    try:
        df = pd.read_excel(path, sheet_name="Orders", engine=None)
    except (ValueError, KeyError):
        df = pd.read_excel(path, sheet_name=0, engine=None)

    # Normalize headers: strip, lowercase, map to snake_case
    df.columns = [str(c).strip().lower() for c in df.columns]
    rename = {k: v for k, v in COLUMN_MAP.items() if k in df.columns}
    df = df.rename(columns=rename)

    # Ensure required columns exist
    required = {"order_id", "order_date", "customer_id", "product_id", "sales", "quantity", "profit"}
    missing = required - set(df.columns)
    if missing:
        raise ValueError(f"Missing required columns: {missing}. Available: {list(df.columns)}")

    # Convert dates to YYYY-MM-DD strings for consistent SQL parsing
    for col in ("order_date", "ship_date"):
        if col in df.columns:
            df[col] = pd.to_datetime(df[col], errors="coerce").dt.strftime("%Y-%m-%d")
            df[col] = df[col].fillna("").astype(str)

    # Convert numeric columns to string (staging is VARCHAR)
    for col in ("sales", "quantity", "discount", "profit"):
        if col in df.columns:
            df[col] = df[col].astype(str)

    return df


def _load_returns(path: Path, engine) -> bool:
    """Load Returns sheet into staging_returns if it exists."""
    try:
        df_ret = pd.read_excel(path, sheet_name="Returns", engine=None)
    except (ValueError, KeyError):
        return False

    df_ret.columns = [str(c).strip().lower() for c in df_ret.columns]
    rename = {"order id": "order_id", "returned": "returned"}
    df_ret = df_ret.rename(columns={k: v for k, v in rename.items() if k in df_ret.columns})
    if "order_id" not in df_ret.columns:
        return False

    # Ensure staging_returns exists
    with engine.connect() as conn:
        conn.execute(text("""
            CREATE TABLE IF NOT EXISTS retail.staging_returns (
                order_id VARCHAR(50),
                returned VARCHAR(20),
                loaded_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        """))
        conn.execute(text("TRUNCATE retail.staging_returns"))
        conn.commit()

    df_ret[["order_id", "returned"]].to_sql(
        "staging_returns",
        engine,
        schema="retail",
        if_exists="append",
        index=False,
    )
    return True


def main() -> int:
    database_url = os.environ.get("DATABASE_URL", "postgresql://postgres:postgres@localhost:5432/retail")
    path = find_superstore_file()
    df = load_excel(path)

    engine = create_engine(database_url)

    with engine.connect() as conn:
        conn.execute(text("CREATE SCHEMA IF NOT EXISTS retail"))
        exists = conn.execute(text("""
            SELECT EXISTS (
                SELECT 1 FROM information_schema.tables
                WHERE table_schema = 'retail' AND table_name = 'staging_superstore'
            )
        """)).scalar()
        if not exists:
            raise SystemExit(
                "Table retail.staging_superstore does not exist. "
                "Run: psql -h localhost -U postgres -d retail -f sql/01_schema.sql"
            )
        conn.execute(text("TRUNCATE retail.staging_superstore"))
        conn.commit()

    # Load Orders to staging
    df.to_sql(
        "staging_superstore",
        engine,
        schema="retail",
        if_exists="append",
        index=False,
        method="multi",
        chunksize=1000,
    )
    print(f"Loaded {len(df)} rows from {path.name} into retail.staging_superstore")

    # Load Returns sheet if it exists
    returns_loaded = _load_returns(path, engine)
    if returns_loaded:
        print(f"Loaded returns data into retail.staging_returns")
    return 0


if __name__ == "__main__":
    sys.exit(main())
