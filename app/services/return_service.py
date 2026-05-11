import yfinance as yf
from datetime import timedelta

from database import conn


def get_pending_return_summaries(limit=20):
    cur = conn.cursor()

    cur.execute("""
        SELECT
            ns.id,
            ns.symbol,
            rn.published_at
        FROM news_summaries ns
        JOIN raw_news rn
            ON rn.id = ns.raw_news_id
        WHERE
            (
                ns.return_1d IS NULL
                OR ns.return_3d IS NULL
                OR ns.return_5d IS NULL
            )
            AND rn.published_at <= now() - interval '7 days'
        ORDER BY rn.published_at ASC
        LIMIT %s;
    """, (limit,))

    rows = cur.fetchall()
    cur.close()

    return rows


def fetch_daily_candles(symbol, published_at):
    start_date = published_at.date()
    end_date = start_date + timedelta(days=14)

    df = yf.download(
        symbol,
        start=start_date,
        end=end_date,
        progress=False,
        auto_adjust=False,
        group_by="column"
    )

    if df.empty:
        return []

    if isinstance(df.columns, type(df.columns)) and hasattr(df.columns, "nlevels") and df.columns.nlevels > 1:
        df.columns = df.columns.get_level_values(0)

    candles = []

    for date, row in df.iterrows():
        close_value = row["Close"]

        if hasattr(close_value, "iloc"):
            close_value = close_value.iloc[0]

        candles.append({
            "date": date.date(),
            "close": float(close_value)
        })

    candles.sort(key=lambda x: x["date"])

    return candles


def calculate_returns(candles):
    if len(candles) < 6:
        return None, None, None

    base_close = candles[0]["close"]

    return_1d = ((candles[1]["close"] - base_close) / base_close) * 100
    return_3d = ((candles[3]["close"] - base_close) / base_close) * 100
    return_5d = ((candles[5]["close"] - base_close) / base_close) * 100

    return return_1d, return_3d, return_5d


def update_summary_returns(summary_id, return_1d, return_3d, return_5d):
    cur = conn.cursor()

    cur.execute("""
        UPDATE news_summaries
        SET
            return_1d = %s,
            return_3d = %s,
            return_5d = %s
        WHERE id = %s;
    """, (
        return_1d,
        return_3d,
        return_5d,
        summary_id
    ))

    conn.commit()
    cur.close()


def update_missing_returns():
    rows = get_pending_return_summaries(limit=20)

    if not rows:
        print("no pending return updates")
        return

    print(f"{len(rows)} summaries to update")

    for summary_id, symbol, published_at in rows:
        try:
            candles = fetch_daily_candles(symbol, published_at)

            return_1d, return_3d, return_5d = calculate_returns(candles)

            if return_1d is None:
                print(f"{symbol}: not enough candle data / summary_id={summary_id}")
                continue

            update_summary_returns(
                summary_id,
                return_1d,
                return_3d,
                return_5d
            )

            print(f"{symbol}: returns updated / summary_id={summary_id}")

        except Exception as e:
            print(f"{symbol}: failed / summary_id={summary_id} / error={e}")


if __name__ == "__main__":
    update_missing_returns()
