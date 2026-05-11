import requests
import os
from collections import defaultdict
from datetime import datetime, timedelta

from database import conn

FINNHUB_API_KEY = os.getenv("FINNHUB_API_KEY")


def get_active_symbols():
    cur = conn.cursor()

    cur.execute("""
        SELECT symbol
        FROM tracked_symbols
        WHERE is_active = true;
    """)

    rows = cur.fetchall()

    cur.close()

    return [row[0] for row in rows]


def fetch_finnhub_news(symbol):
    if not FINNHUB_API_KEY:
        raise RuntimeError("FINNHUB_API_KEY is not configured.")

    today = datetime.utcnow().date()
    from_date = today - timedelta(days=30)

    url = (
        "https://finnhub.io/api/v1/company-news"
        f"?symbol={symbol}"
        f"&from={from_date}"
        f"&to={today}"
        f"&token={FINNHUB_API_KEY}"
    )

    response = requests.get(url, timeout=30)

    response.raise_for_status()

    return response.json()


def save_raw_news(symbol, news):
    cur = conn.cursor()

    cur.execute("""
        INSERT INTO raw_news (
            id,
            symbol,
            headline,
            summary,
            published_at
        )
        VALUES (%s, %s, %s, %s, to_timestamp(%s))
        ON CONFLICT (id) DO NOTHING;
    """, (
        news["id"],
        symbol,
        news["headline"],
        news.get("summary"),
        news["datetime"]
    ))

    conn.commit()

    cur.close()


def collect_news_for_symbol(symbol):
    try:
        news_list = fetch_finnhub_news(symbol)

        if not news_list:
            print(f"{symbol}: no news found")
            return

        date_count = defaultdict(int)

        saved_count = 0

        for news in news_list:
            news_date = datetime.utcfromtimestamp(
                news["datetime"]
            ).date()

            if date_count[news_date] >= 5:
                continue

            save_raw_news(symbol, news)

            date_count[news_date] += 1
            saved_count += 1

        print(f"{symbol}: saved {saved_count} news")

    except Exception as e:
        print(f"{symbol}: failed / error={e}")


def collect_news_for_all_symbols():
    symbols = get_active_symbols()

    if not symbols:
        print("no active symbols found")
        return

    print(f"collecting news for {len(symbols)} symbols")

    for symbol in symbols:
        collect_news_for_symbol(symbol)


if __name__ == "__main__":
    collect_news_for_all_symbols()
