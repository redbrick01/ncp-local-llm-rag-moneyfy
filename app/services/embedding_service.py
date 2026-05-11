from sentence_transformers import SentenceTransformer

from database import conn

MODEL_NAME = "intfloat/multilingual-e5-small"

embedding_model = None


def get_embedding_model():
    global embedding_model

    if embedding_model is None:
        print("loading embedding model...", flush=True)
        embedding_model = SentenceTransformer(MODEL_NAME)
        print("embedding model loaded", flush=True)

    return embedding_model


def get_pending_embedding_summaries(limit=10):
    cur = conn.cursor()

    cur.execute("""
        SELECT
            ns.id,
            ns.symbol,
            rn.headline,
            ns.llm_summary,
            ns.sentiment
        FROM news_summaries ns
        JOIN raw_news rn
            ON rn.id = ns.raw_news_id
        WHERE ns.embedding IS NULL
        ORDER BY ns.created_at ASC
        LIMIT %s;
    """, (limit,))

    rows = cur.fetchall()
    cur.close()

    return rows


def create_embedding(text):
    model = get_embedding_model()
    embedding = model.encode(text)

    return embedding.tolist()


def update_embedding(summary_id, embedding):
    cur = conn.cursor()

    cur.execute("""
        UPDATE news_summaries
        SET embedding = %s
        WHERE id = %s;
    """, (
        embedding,
        summary_id
    ))

    conn.commit()
    cur.close()


def process_pending_embeddings():
    rows = get_pending_embedding_summaries(limit=10)

    if not rows:
        print("no pending embeddings found", flush=True)
        return

    print(f"{len(rows)} summaries to embed", flush=True)

    for summary_id, symbol, headline, llm_summary, sentiment in rows:
        try:
            print(f"embedding: {symbol} / summary_id={summary_id}", flush=True)

            embedding_text = f"""
Symbol: {symbol}
Headline: {headline}
Summary: {llm_summary}
Sentiment: {sentiment or "neutral"}
"""

            embedding = create_embedding(embedding_text)

            update_embedding(
                summary_id=summary_id,
                embedding=embedding
            )

            print(f"embedded: {symbol} / summary_id={summary_id}", flush=True)

        except Exception as e:
            print(f"failed embedding: {symbol} / summary_id={summary_id} / error={e}", flush=True)


if __name__ == "__main__":
    process_pending_embeddings()
