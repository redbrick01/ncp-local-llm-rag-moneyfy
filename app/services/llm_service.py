import json
import re
import requests

from database import conn

OLLAMA_URL = "http://localhost:11434/api/generate"
MODEL_NAME = "qwen2.5:3b"


def get_latest_unprocessed_news_per_symbol():
    cur = conn.cursor()

    cur.execute("""
        SELECT DISTINCT ON (symbol)
            id,
            symbol,
            headline,
            summary
        FROM raw_news
        WHERE is_processed = false
        ORDER BY symbol, published_at DESC;
    """)

    rows = cur.fetchall()
    cur.close()

    return rows


def extract_json(text):
    match = re.search(r"\{.*\}", text, re.DOTALL)

    if not match:
        raise ValueError("No JSON found in LLM response")

    return json.loads(match.group())


def summarize_news_with_llm(headline, summary):
    summary = (summary or "")[:1500]

    prompt = f"""
You are a financial news summarizer.

Summarize the following news in Korean.
Return ONLY valid JSON.
Do not include markdown.
Do not include explanation.

News headline:
{headline}

News summary:
{summary}

JSON format:
{{
  "llm_summary": "한국어 요약문",
  "sentiment": "positive",
  "importance": 0.7
}}

sentiment must be one of:
positive, neutral, negative

importance must be a number between 0 and 1.
"""

    response = requests.post(
        OLLAMA_URL,
        json={
            "model": MODEL_NAME,
            "prompt": prompt,
            "stream": False,
            "options": {
                "num_predict": 200,
                "temperature": 0.2
            }
        },
        timeout=180
    )

    response.raise_for_status()

    text = response.json()["response"].strip()

    return extract_json(text)


def save_news_summary(raw_news_id, symbol, result):
    cur = conn.cursor()

    cur.execute("""
        INSERT INTO news_summaries (
            raw_news_id,
            symbol,
            llm_summary,
            sentiment,
            importance
        )
        VALUES (%s, %s, %s, %s, %s);
    """, (
        raw_news_id,
        symbol,
        result["llm_summary"],
        result.get("sentiment", "neutral"),
        float(result.get("importance", 0.5))
    ))

    cur.execute("""
        UPDATE raw_news
        SET is_processed = true
        WHERE id = %s;
    """, (raw_news_id,))

    conn.commit()
    cur.close()


def process_latest_news_per_symbol():
    news_rows = get_latest_unprocessed_news_per_symbol()

    if not news_rows:
        print("no unprocessed news found", flush=True)
        return

    print(f"{len(news_rows)} news items to process", flush=True)

    for raw_news_id, symbol, headline, summary in news_rows:
        try:
            print(f"summarizing: {symbol} / raw_news_id={raw_news_id}", flush=True)

            result = summarize_news_with_llm(
                headline=headline,
                summary=summary
            )

            save_news_summary(
                raw_news_id=raw_news_id,
                symbol=symbol,
                result=result
            )

            print(f"processed summary: {symbol} / raw_news_id={raw_news_id}", flush=True)

        except Exception as e:
            print(f"failed: {symbol} / raw_news_id={raw_news_id} / error={e}", flush=True)


if __name__ == "__main__":
    process_latest_news_per_symbol()
