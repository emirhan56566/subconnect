FROM python:3.12-slim-bookworm
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1 OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 PGSSLROOTCERT=/etc/ssl/certs/ca-certificates.crt
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates fonts-dejavu-core poppler-utils tesseract-ocr-deu tesseract-ocr-eng tesseract-ocr && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY requirements.txt .
RUN grep -v '^playwright' requirements.txt > runtime.txt && pip install --no-cache-dir --only-binary=:all: -r runtime.txt gunicorn==27.0.1
COPY connect161.py analysis80.py billing.py core.py dispatch.py erp.py invoice_pdf.py operations.py server.py storage83.py trades.json hosted.py ./
RUN python -c "import ssl,urllib.request; ca=urllib.request.urlopen('https://supabase-downloads.s3-ap-southeast-1.amazonaws.com/prod/ssl/prod-ca-2021.crt', timeout=30).read(); ssl.create_default_context(cadata=ca.decode('ascii')); open('/app/supabase.crt','wb').write(ca)"
ENV PGSSLROOTCERT=/app/supabase.crt
USER 65534:65534
CMD ["sh","-c","exec gunicorn --bind 0.0.0.0:${PORT:-10000} --workers 1 --threads 3 --timeout 120 --preload hosted:application"]
