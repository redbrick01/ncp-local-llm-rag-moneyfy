# Worker 서버 Cron 설정

Worker 서버는 뉴스 수집, 요약, 임베딩, 수익률 계산, RAG 인사이트 생성 작업을 백그라운드로 실행합니다.

- 내부 IP: `10.0.10.6`
- 프로젝트 경로: `/root/moneyfy-api`
- Python 인터프리터: `/root/venv/bin/python`

## 환경변수

실제 값은 Worker 서버에만 설정합니다. 실제 비밀값은 커밋하지 않습니다.

```bash
export DB_HOST="10.0.40.6"
export DB_PORT="5432"
export DB_NAME="{데이터베이스 이름}"
export DB_USER="{데이터베이스 사용자}"
export DB_PASSWORD="{데이터베이스 비밀번호}"
export DB_SSLMODE="prefer"
export FINNHUB_API_KEY="{Finnhub API 키}"
```

cron은 로그인 셸의 환경변수를 자동으로 물려받지 않습니다. 운영에서는 비밀값을 `/root/moneyfy-api/secrets/ncp-postgres.env` 같은 파일에 저장하고 각 cron 명령에서 source 합니다.

예시:

```bash
export DB_HOST="10.0.40.6"
export DB_PORT="5432"
export DB_NAME="{데이터베이스 이름}"
export DB_USER="{데이터베이스 사용자}"
export DB_PASSWORD="{데이터베이스 비밀번호}"
export DB_SSLMODE="prefer"
export FINNHUB_API_KEY="{Finnhub API 키}"
```

## Cron 작업

```cron
*/30 * * * * cd /root/moneyfy-api && . /root/moneyfy-api/secrets/ncp-postgres.env && flock -n /tmp/finnhub_service.lock /root/venv/bin/python finnhub_service.py >> logs/finnhub.log 2>&1

*/5 * * * * cd /root/moneyfy-api && . /root/moneyfy-api/secrets/ncp-postgres.env && flock -n /tmp/llm_service.lock /root/venv/bin/python llm_service.py >> logs/llm.log 2>&1

*/15 * * * * cd /root/moneyfy-api && . /root/moneyfy-api/secrets/ncp-postgres.env && flock -n /tmp/embedding_service.lock /root/venv/bin/python embedding_service.py >> logs/embedding.log 2>&1

0 7 * * * cd /root/moneyfy-api && . /root/moneyfy-api/secrets/ncp-postgres.env && flock -n /tmp/return_service.lock /root/venv/bin/python return_service.py >> logs/returns.log 2>&1

0 * * * * cd /root/moneyfy-api && . /root/moneyfy-api/secrets/ncp-postgres.env && flock -n /tmp/rag_service.lock /root/venv/bin/python rag_service.py >> logs/rag.log 2>&1
```

## 작업 설명

- `finnhub_service.py`: 30분마다 실행하며 `logs/finnhub.log`에 로그를 남깁니다.
- `llm_service.py`: 5분마다 실행하며 `logs/llm.log`에 로그를 남깁니다.
- `embedding_service.py`: 15분마다 실행하며 `logs/embedding.log`에 로그를 남깁니다.
- `return_service.py`: 매일 07:00에 실행하며 `logs/returns.log`에 로그를 남깁니다.
- `rag_service.py`: 매시간 실행하며 `logs/rag.log`에 로그를 남깁니다.

## Lock 파일

각 작업은 `flock -n`을 사용해 이전 실행이 끝나지 않았으면 새 실행을 건너뜁니다.

- `/tmp/finnhub_service.lock`
- `/tmp/llm_service.lock`
- `/tmp/embedding_service.lock`
- `/tmp/return_service.lock`
- `/tmp/rag_service.lock`

## 로그 확인

작업별 로그:

```bash
cd /root/moneyfy-api
tail -n 100 logs/finnhub.log
tail -n 100 logs/llm.log
tail -n 100 logs/embedding.log
tail -n 100 logs/returns.log
tail -n 100 logs/rag.log
```

에러 검색:

```bash
grep -RniE "error|traceback|exception|failed|no pg_hba|connection|not configured" logs
```

cron 실행 여부:

```bash
journalctl -u cron -n 100 --no-pager
grep CRON /var/log/syslog | tail -n 100
```

로그에 실행 시간을 명시하려면 cron 명령 앞뒤에 `date`를 출력합니다. cron에서는 `%`를 특별하게 처리하므로 `\%`처럼 escape 해야 합니다.

```cron
*/30 * * * * cd /root/moneyfy-api && . /root/moneyfy-api/secrets/ncp-postgres.env && echo "===== finnhub start $(date '+\%Y-\%m-\%d \%H:\%M:\%S') =====" >> logs/finnhub.log && flock -n /tmp/finnhub_service.lock /root/venv/bin/python finnhub_service.py >> logs/finnhub.log 2>&1 && echo "===== finnhub end $(date '+\%Y-\%m-\%d \%H:\%M:\%S') =====" >> logs/finnhub.log
```

## 데이터 적재 확인

cron이 실행되는 것과 실제 데이터가 쌓이는 것은 별개입니다. Worker 서버 또는 DB 접속 가능한 서버에서 아래 쿼리로 파이프라인 진행 상태를 확인합니다.

```sql
SELECT symbol, published_at FROM raw_news ORDER BY published_at DESC LIMIT 5;
SELECT symbol, created_at FROM news_summaries ORDER BY created_at DESC LIMIT 5;
SELECT symbol, updated_at FROM stock_insights ORDER BY updated_at DESC LIMIT 5;
```
