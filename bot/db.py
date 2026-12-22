"""Supabase REST bilan oddiy async mijoz."""
import httpx


class DB:
    def __init__(self, url: str, service_key: str, anon_key: str = "") -> None:
        base_url = url.rstrip("/")
        self.base = f"{base_url}/rest/v1"
        self.functions_base = f"{base_url}/functions/v1"
        self.service_key = service_key
        self.anon_key = anon_key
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

    async def rpc(self, name: str, params: dict | None = None):
        """PostgREST RPC funksiyasini chaqiradi."""
        r = await self.client.post(f"{self.base}/rpc/{name}", json=params or {})
        r.raise_for_status()
        return r.json() if r.content else None

    async def invoke_function(self, name: str, payload: dict) -> dict | None:
        """Supabase Edge Function ni chaqiradi. Kalit yo'q yoki xato bo'lsa None qaytaradi."""
        key = self.anon_key or self.service_key
        headers = {"apikey": key, "Content-Type": "application/json"}
        if self.anon_key:
            headers["Authorization"] = f"Bearer {self.anon_key}"
        elif self.service_key.count(".") == 2:
            headers["Authorization"] = f"Bearer {self.service_key}"
        try:
            r = await self.client.post(
                f"{self.functions_base}/{name}",
                json=payload,
                headers=headers,
                timeout=30.0,
            )
            if r.status_code >= 400:
                return None
            return r.json()
        except Exception:
            return None

    async def close(self) -> None:
        await self.client.aclose()
