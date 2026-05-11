import os
import traceback
from urllib import parse, request as urlrequest
from urllib.error import HTTPError, URLError

from fastapi import FastAPI, HTTPException, Request, Response
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel

from database import db_cursor

app = FastAPI()

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.middleware("http")
async def log_requests(request: Request, call_next):
    print(
        f"{request.method} {request.url.path}",
        flush=True,
    )
    try:
        return await call_next(request)
    except Exception:
        print(
            f"Unhandled error while handling {request.method} {request.url.path}",
            flush=True,
        )
        traceback.print_exc()
        raise


class SymbolCreateRequest(BaseModel):
    symbol: str
    company_name: str | None = None


class VoiceNewsSummary(BaseModel):
    headline: str
    summary: str


class VoiceInsightRequest(BaseModel):
    symbol: str
    insight_summary: str
    news_summaries: list[VoiceNewsSummary] = []


@app.post("/symbols")
def add_symbol(request: SymbolCreateRequest):
    symbol = request.symbol.upper().strip()
    print(f"add_symbol: {symbol}", flush=True)

    with db_cursor(commit=True) as cur:
        cur.execute("""
            INSERT INTO tracked_symbols (
                symbol,
                company_name,
                is_active
            )
            VALUES (%s, %s, true)
            ON CONFLICT (symbol)
            DO UPDATE SET
                is_active = true,
                company_name = COALESCE(EXCLUDED.company_name, tracked_symbols.company_name);
        """, (
            symbol,
            request.company_name
        ))

    return {
        "status": "ok",
        "symbol": symbol
    }


@app.get("/insights/{symbol}")
def get_insight(symbol: str):
    symbol = symbol.upper().strip()
    print(f"get_insight: {symbol}", flush=True)

    with db_cursor() as cur:
        cur.execute("""
            SELECT
                symbol,
                insight_summary,
                overall_view,
                confidence,
                updated_at
            FROM stock_insights
            WHERE symbol = %s;
        """, (symbol,))

        row = cur.fetchone()

    if not row:
        return {
            "status": "not_found",
            "symbol": symbol,
            "message": "아직 생성된 인사이트가 없습니다."
        }

    return {
        "status": "ok",
        "symbol": row[0],
        "insight_summary": row[1],
        "overall_view": row[2],
        "confidence": row[3],
        "updated_at": row[4]
    }


@app.get("/summaries/{symbol}")
def get_summaries(symbol: str, limit: int = 10):
    symbol = symbol.upper().strip()
    print(f"get_summaries: {symbol} limit={limit}", flush=True)

    with db_cursor() as cur:
        cur.execute("""
            SELECT
                ns.id,
                ns.symbol,
                ns.llm_summary,
                ns.sentiment,
                ns.importance,
                ns.return_1d,
                ns.return_3d,
                ns.return_5d,
                rn.headline,
                rn.published_at
            FROM news_summaries ns
            JOIN raw_news rn
                ON rn.id = ns.raw_news_id
            WHERE ns.symbol = %s
            ORDER BY rn.published_at DESC
            LIMIT %s;
        """, (
            symbol,
            limit
        ))

        rows = cur.fetchall()

    return {
        "status": "ok",
        "symbol": symbol,
        "summaries": [
            {
                "id": row[0],
                "symbol": row[1],
                "llm_summary": row[2],
                "sentiment": row[3],
                "importance": row[4],
                "return_1d": row[5],
                "return_3d": row[6],
                "return_5d": row[7],
                "headline": row[8],
                "published_at": row[9]
            }
            for row in rows
        ]
    }


@app.post("/voice/insight")
def create_insight_voice(request: VoiceInsightRequest):
    client_id = os.getenv("CLOVA_VOICE_CLIENT_ID")
    client_secret = os.getenv("CLOVA_VOICE_CLIENT_SECRET")
    api_url = os.getenv(
        "CLOVA_VOICE_API_URL",
        "https://naveropenapi.apigw.ntruss.com/tts-premium/v1/tts",
    )

    if not client_id or not client_secret:
        raise HTTPException(
            status_code=503,
            detail="Clova Voice credentials are not configured.",
        )

    symbol = request.symbol.upper().strip()
    text_parts = [
        f"{symbol} 인사이트입니다.",
        request.insight_summary.strip(),
    ]

    if request.news_summaries:
        text_parts.append("관련 뉴스 요약입니다.")
        for index, news in enumerate(request.news_summaries[:5], start=1):
            text_parts.append(
                f"{index}. {news.headline.strip()}. {news.summary.strip()}"
            )

    text = " ".join(part for part in text_parts if part).strip()
    if not text:
        raise HTTPException(status_code=400, detail="No text to synthesize.")

    # Keep the request compact for TTS latency and provider text limits.
    text = text[:3000]

    form = parse.urlencode({
        "speaker": os.getenv("CLOVA_VOICE_SPEAKER", "nara"),
        "volume": "0",
        "speed": "0",
        "pitch": "0",
        "format": "mp3",
        "text": text,
    }).encode("utf-8")

    clova_request = urlrequest.Request(
        api_url,
        data=form,
        headers={
            "X-NCP-APIGW-API-KEY-ID": client_id,
            "X-NCP-APIGW-API-KEY": client_secret,
            "Content-Type": "application/x-www-form-urlencoded",
        },
        method="POST",
    )

    try:
        with urlrequest.urlopen(clova_request, timeout=30) as clova_response:
            audio = clova_response.read()
    except HTTPError as error:
        detail = error.read().decode("utf-8", errors="replace")
        raise HTTPException(
            status_code=502,
            detail=f"Clova Voice error {error.code}: {detail}",
        ) from error
    except URLError as error:
        raise HTTPException(
            status_code=502,
            detail=f"Clova Voice request failed: {error.reason}",
        ) from error

    return Response(content=audio, media_type="audio/mpeg")
