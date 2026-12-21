"""Supabase REST bilan oddiy async mijoz."""
import httpx


class DB:
    def __init__(self, url: str, service_key: str) -> None:
        self.base = f"{url.rstrip('/')}/rest/v1"
        headers = {
            "apikey": service_key,
            "Content-Type": "application/json",
        }
        # Yangi sb_secret_... kalitlari JWT emas: ularni faqat apikey sarlavhasida yuborish kerak.
        # Eski service_role JWT kaliti uchun Authorization ham qo'shiladi.
        if service_key.count(".") == 2:
            headers["Authorization"] = f"Bearer {service_key}"
        self.client = httpx.AsyncClient(headers=headers, timeout=15.0)

    async def get(self, table: str, params: dict | None = None) -> list:
        r = await self.client.get(f"{self.base}/{table}", params=params or {})
        r.raise_for_status()
        return r.json()

    async def post(self, table: str, data, params: dict | None = None, prefer: str | None = None) -> list:
        headers = {"Prefer": prefer} if prefer else None
        r = await self.client.post(f"{self.base}/{table}", json=data, params=params or {}, headers=headers)
        r.raise_for_status()
        return r.json() if r.content else []

    async def patch(self, table: str, params: dict, data: dict) -> list:
        r = await self.client.patch(f"{self.base}/{table}", params=params, json=data)
        r.raise_for_status()
        return r.json() if r.content else []

    async def close(self) -> None:
        await self.client.aclose()
