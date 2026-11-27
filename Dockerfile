FROM python:3.12-slim
WORKDIR /app
# TODO 1: copy ONLY requirements.txt first, so this layer stays cached when only the code changes
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
RUN useradd --create-home appuser
# TODO 2: copy the code
COPY app.py .
ENV APP_COLOR=blue
EXPOSE 8000
# TODO 3: run as an unprivileged user
USER appuser
CMD ["python", "app.py"]
