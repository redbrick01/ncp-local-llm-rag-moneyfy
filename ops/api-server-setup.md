# API 서버 설정

API 서버는 FastAPI 엔드포인트만 제공하며, 공용 PostgreSQL 데이터베이스에 연결합니다.

- 공개 API: `http://101.79.8.35:8000`
- 내부 IP: `10.0.50.6`
- 데이터베이스 호스트: `10.0.40.6:5432`

API 서버에는 Ollama, cron 작업, Finnhub Worker, 임베딩 모델 Worker, yfinance 수익률 Worker가 필요하지 않습니다.

## 필요 파일

API 서버의 `/root/moneyfy-api` 경로에 아래 파일을 배치합니다.

- `main.py`
- `database.py`

## Python 설정

```bash
apt update
apt install -y python3 python3-pip python3-venv

python3 -m venv /root/venv
source /root/venv/bin/activate

pip install fastapi uvicorn psycopg2-binary pydantic
```

## 환경변수

실제 값은 서버에만 설정합니다. 실제 비밀값은 커밋하지 않습니다.

```bash
export DB_HOST="10.0.40.6"
export DB_PORT="5432"
export DB_NAME="{데이터베이스 이름}"
export DB_USER="{데이터베이스 사용자}"
export DB_PASSWORD="{데이터베이스 비밀번호}"
export DB_SSLMODE="require"
export CLOVA_VOICE_CLIENT_ID="{NCP 애플리케이션 client id}"
export CLOVA_VOICE_CLIENT_SECRET="{NCP 애플리케이션 client secret}"
export CLOVA_VOICE_SPEAKER="nara"
```

systemd로 실행하는 경우 `moneyfy-api` 서비스에도 동일한 값을 추가합니다.

```ini
[Service]
Environment="DB_HOST=10.0.40.6"
Environment="DB_PORT=5432"
Environment="DB_NAME={데이터베이스 이름}"
Environment="DB_USER={데이터베이스 사용자}"
Environment="DB_PASSWORD={데이터베이스 비밀번호}"
Environment="DB_SSLMODE=require"
Environment="CLOVA_VOICE_CLIENT_ID={NCP 애플리케이션 client id}"
Environment="CLOVA_VOICE_CLIENT_SECRET={NCP 애플리케이션 client secret}"
Environment="CLOVA_VOICE_SPEAKER=nara"
```

설정 후 서비스를 재시작합니다.

```bash
systemctl daemon-reload
systemctl restart moneyfy-api
```

## DB 연결 테스트

```bash
cd /root/moneyfy-api
/root/venv/bin/python database.py
```

정상 출력:

```text
DB connected
```

서버 실행이 멈춘 것처럼 보이면 DB 네트워크 연결을 먼저 확인합니다.

```bash
nc -vz 10.0.40.6 5432
```

## API 수동 실행

```bash
cd /root/moneyfy-api
/root/venv/bin/uvicorn main:app --host 0.0.0.0 --port 8000
```

## 엔드포인트

- `POST /symbols`
- `GET /insights/{symbol}`
- `GET /summaries/{symbol}`
- `POST /voice/insight`
