# Two stages: the first installs dependencies, the second copies only what
# is needed to run. The final image is smaller and has no build tools.

FROM python:3.13-slim AS build
WORKDIR /build
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

FROM python:3.13-slim
WORKDIR /srv
COPY --from=build /install /usr/local
COPY app ./app

# CI passes the git commit here, so the page shows exactly which build runs.
ARG APP_VERSION=dev
ENV APP_VERSION=$APP_VERSION \
    PYTHONUNBUFFERED=1

# Never run as root inside the container.
RUN useradd --uid 10001 --no-create-home app
USER 10001

EXPOSE 8000
CMD ["uvicorn", "--factory", "app.main:create_app", "--host", "0.0.0.0", "--port", "8000", "--no-access-log"]
