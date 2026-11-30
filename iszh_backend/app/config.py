from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    DATABASE_URL: str
    SOURCE_DATABASE_URL: str | None = None   # БД, где лежит схема iszh
    ISZH_MODE: str = "sql"                   # sql = имитация ИСЖ; http = настоящий API (позже)
    SYNC_INTERVAL_SEC: int = 60              # автосинхронизация раз в N секунд, 0 = выключить
    DEVICE_API_KEY: str = "change-me"        # ключ для M5Stack

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")


settings = Settings()