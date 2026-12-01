import os
import httpx
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

OLLAMA_URL = os.getenv("OLLAMA_URL", "http://ollama.ai-lab.svc.cluster.local:11434")
MODEL = os.getenv("OLLAMA_MODEL", "tinyllama")

app = FastAPI(title="Azure AKS AI Lab API", version="1.0.0")

class Prompt(BaseModel):
    prompt: str

@app.get("/health")
async def health():
    return {"status": "ok"}

@app.post("/generate")
async def generate(body: Prompt):
    try:
        async with httpx.AsyncClient(timeout=180) as client:
            response = await client.post(
                f"{OLLAMA_URL}/api/generate",
                json={"model": MODEL, "prompt": body.prompt, "stream": False},
            )
            response.raise_for_status()
            return response.json()
    except httpx.HTTPError as exc:
        raise HTTPException(status_code=502, detail=f"Ollama request failed: {exc}")
