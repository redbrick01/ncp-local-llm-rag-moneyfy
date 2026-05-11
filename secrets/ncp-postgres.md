# NCP Cloud DB for PostgreSQL

## 연결

DB 접속 정보는 커밋하지 않고 환경변수로 주입합니다.

```bash
psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME"
```

## 데이터베이스

- 호스트: `10.0.40.6`
- 포트: `5432`
- 사용자: `DB_USER` 환경변수로 설정
- 데이터베이스: `DB_NAME` 환경변수로 설정
- 비밀번호: `DB_PASSWORD` 환경변수로 설정

로컬 실제 접속 정보는 `secrets/ncp-postgres.env`에 저장합니다. 이 파일은 git에서 제외됩니다. 공유 가능한 템플릿은 `secrets/ncp-postgres.env.example`입니다.

## 테이블

### `tracked_symbols`

FastAPI 서버에서 추적할 종목을 저장합니다.

```sql
CREATE TABLE tracked_symbols (
    symbol TEXT PRIMARY KEY,
    company_name TEXT,
    is_active BOOLEAN DEFAULT true,
    last_news_fetch_at TIMESTAMPTZ,
    last_insight_generated_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT now(),
    updated_at TIMESTAMPTZ DEFAULT now()
);
```

목적:

- `TSLA`, `NVDA` 같은 추적 종목 저장
- `is_active` 값으로 수집 활성/비활성 관리
- 마지막 뉴스 수집 및 인사이트 생성 시각 저장

### `raw_news`

Finnhub API에서 수집한 원본 뉴스를 저장합니다.

```sql
CREATE TABLE raw_news (
    id BIGINT PRIMARY KEY,
    symbol TEXT NOT NULL,
    headline TEXT NOT NULL,
    summary TEXT,
    published_at TIMESTAMPTZ,
    is_processed BOOLEAN DEFAULT false
);
```

목적:

- 종목별 원본 Finnhub 뉴스 저장
- 인사이트 생성 전 headline, summary, publish timestamp 보관
- `is_processed`로 처리 여부 추적

### `news_summaries`

LLM으로 생성한 뉴스 요약, 감성, 중요도, 수익률, 임베딩을 저장합니다.

```sql
CREATE TABLE news_summaries (
    id BIGSERIAL PRIMARY KEY,
    raw_news_id BIGINT REFERENCES raw_news(id),
    symbol TEXT NOT NULL,
    llm_summary TEXT NOT NULL,
    sentiment TEXT,
    importance DOUBLE PRECISION,
    return_1d DOUBLE PRECISION,
    return_3d DOUBLE PRECISION,
    return_5d DOUBLE PRECISION,
    embedding VECTOR(384),
    created_at TIMESTAMPTZ DEFAULT now()
);
```

목적:

- `raw_news` 기반 LLM 요약 저장
- 감성, 중요도, 단기 수익률 지표 저장
- 의미 검색과 RAG에 사용할 384차원 임베딩 저장
- `raw_news_id`로 원본 뉴스와 연결

### `stock_insights`

요약 뉴스와 유사 과거 뉴스를 기반으로 생성한 종목별 RAG 인사이트를 저장합니다.

```sql
CREATE TABLE stock_insights (
    symbol TEXT PRIMARY KEY,
    insight_summary TEXT NOT NULL,
    overall_view TEXT,
    confidence TEXT,
    updated_at TIMESTAMPTZ DEFAULT now()
);
```

목적:

- 종목별 최신 RAG 인사이트 저장
- 전체 관점과 신뢰도 라벨 저장
- `symbol`을 기본키로 사용해 종목당 하나의 최신 인사이트 유지
