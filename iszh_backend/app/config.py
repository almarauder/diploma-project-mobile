from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):

    APP_ENV: str = "development"            # production | development
    DATABASE_URL: str
    SOURCE_DATABASE_URL: str | None = None
    ISZH_MODE: str = "sql"
    SYNC_INTERVAL_SEC: int = 60
    DEVICE_API_KEY: str = "change-me"
    ADMIN_API_KEY: str = ""
    CORS_ORIGINS: str = ""                  # через запятую; пусто = CORS выключен (мобильному приложению не нужен)
    ENABLE_DOCS: bool = True                # в боевом режиме поставь false

    # вход
    JWT_SECRET: str = ""
    ACCESS_TTL_MIN: int = 60
    REFRESH_TTL_DAYS: int = 30
    CONSENT_VERSION: str = "2026-12"        # версия текста согласия; изменишь — все примут заново
    VALIDATE_IIN_CHECKSUM: bool = True
    SMS_PROVIDER: str = "console"           # mobizon | smsc | console (console только для разработки)
    SMS_SENDER: str = ""
    SMS_CODE_TTL_MIN: int = 5
    SMS_DAILY_LIMIT: int = 500              # общий предел SMS в сутки, защита бюджета
    MOBIZON_API_KEY: str = ""
    MOBIZON_API_URL: str = "https://api.mobizon.kz"
    SMSC_LOGIN: str = ""
    SMSC_PASSWORD: str = ""
    TEST_PHONES: str = ""

    # ИИ
    LLM_BASE_URL: str = 'https://generativelanguage.googleapis.com/v1beta/openai'
    LLM_MODEL: str = "gemini-3.5-flash-lite"
    LLM_API_KEY: str = ""
    CHAT_LIMIT_PER_HOUR: int = 30
    CHAT_LIMIT_PER_DAY: int = 100

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    @property
    def is_prod(self) -> bool:
        return self.APP_ENV == "production"

settings = Settings()