import json
import re
import requests

from database import conn

OLLAMA_URL = "http://localhost:11434/api/generate"
MODEL_NAME = "qwen2.5:3b"


def get_latest_summary_per_symbol():
    cur = conn.cursor()

    cur.execute("""
        SELECT DISTINCT ON (symbol)
            id,
            symbol,
            llm_summary,
            sentiment,
            importance,
            embedding::text
        FROM news_summaries
        WHERE embedding IS NOT NULL
        ORDER BY symbol, created_at DESC;
    """)

    rows = cur.fetchall()
    cur.close()

    return rows


def search_similar_news(symbol, latest_summary_id, latest_embedding, limit=5):
    cur = conn.cursor()

    cur.execute("""
        SELECT
            id,
            llm_summary,
            sentiment,
            importance,
            return_1d,
            return_3d,
            return_5d
        FROM news_summaries
        WHERE symbol = %s
          AND id <> %s
          AND embedding IS NOT NULL
        ORDER BY embedding <-> %s::vector
        LIMIT %s;
    """, (
        symbol,
        latest_summary_id,
        latest_embedding,
        limit
    ))

    rows = cur.fetchall()
    cur.close()

    return rows


def extract_json(text):
    match = re.search(r"\{.*\}", text, re.DOTALL)

    if not match:
        raise ValueError("No JSON found in LLM response")

    return json.loads(match.group())


def generate_insight_with_llm(symbol, latest_summary, similar_news):
    context = ""

    for idx, row in enumerate(similar_news, start=1):
        (
            summary_id,
            llm_summary,
            sentiment,
            importance,
            return_1d,
            return_3d,
            return_5d
        ) = row

        context += f"""
[{idx}]
Summary: {llm_summary}
Sentiment: {sentiment}
Importance: {importance}
Return 1D: {return_1d}
Return 3D: {return_3d}
Return 5D: {return_5d}
"""

    prompt = f"""
You are a financial insight analyst.

Analyze the latest news for {symbol} using the similar past news below.
Write the result in Korean.
Return ONLY valid JSON.
Do not include markdown.
Do not include explanation.

[Latest news]
{latest_summary}

[Similar past news]
{context}

JSON format:
{{
  "insight_summary": "한국어 인사이트 요약",
  "overall_view": "positive",
  "confidence": "medium"
}}

overall_view must be one of:
positive, neutral, negative

confidence must be one of:
low, medium, high
"""

    response = requests.post(
        OLLAMA_URL,
        json={
            "model": MODEL_NAME,
            "prompt": prompt,
            "stream": False,
            "options": {
                "num_predict": 300,
                "temperature": 0.2
            }
        },
        timeout=180
    )

    response.raise_for_status()

    text = response.json()["response"].strip()

    return extract_json(text)


def save_stock_insight(symbol, insight):
    cur = conn.cursor()

    cur.execute("""
        INSERT INTO stock_insights (
            symbol,
            insight_summary,
            overall_view,
            confidence,
            updated_at
        )
        VALUES (%s, %s, %s, %s, now())
        ON CONFLICT (symbol)
        DO UPDATE SET
            insight_summary = EXCLUDED.insight_summary,
            overall_view = EXCLUDED.overall_view,
            confidence = EXCLUDED.confidence,
            updated_at = now();
    """, (
        symbol,
        insight["insight_summary"],
        insight.get("overall_view", "neutral"),
        insight.get("confidence", "medium")
    ))

    conn.commit()
    cur.close()


def generate_insights_for_all_symbols():
    latest_rows = get_latest_summary_per_symbol()

    if not latest_rows:
        print("no embedded summaries found", flush=True)
        return

    print(f"{len(latest_rows)} symbols to generate insights", flush=True)

    for row in latest_rows:
        (
            latest_summary_id,
            symbol,
            latest_summary,
            sentiment,
            importance,
            latest_embedding
        ) = row

        try:
            print(f"RAG searching: {symbol}", flush=True)

            similar_news = search_similar_news(
                symbol=symbol,
                latest_summary_id=latest_summary_id,
                latest_embedding=latest_embedding,
                limit=5
            )

            if not similar_news:
                print(f"{symbol}: no similar news found", flush=True)
                continue

            print(f"generating insight: {symbol}", flush=True)

            insight = generate_insight_with_llm(
                symbol=symbol,
                latest_summary=latest_summary,
                similar_news=similar_news
            )

            save_stock_insight(
                symbol=symbol,
                insight=insight
            )

            print(f"saved insight: {symbol}", flush=True)

        except Exception as e:
            print(f"failed insight: {symbol} / error={e}", flush=True)


if __name__ == "__main__":
    generate_insights_for_all_symbols()
