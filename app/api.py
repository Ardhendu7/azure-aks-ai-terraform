
import os
import httpx

from datetime import datetime
from zoneinfo import ZoneInfo
from pathlib import Path

from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
from fastapi.staticfiles import StaticFiles
from fastapi.responses import FileResponse

OLLAMA_URL = os.getenv(
    "OLLAMA_URL",
    "http://ollama.ai-lab.svc.cluster.local:11434"
)

MODEL = os.getenv("OLLAMA_MODEL", "tinyllama")

app = FastAPI(
    title="Azure AKS AI Lab API",
    version="1.0.0"
)


class Prompt(BaseModel):
    prompt: str


@app.get("/health")
async def health():
    return {"status": "ok"}


@app.post("/generate")
async def generate(request: Prompt):

    current_time = datetime.now(
        ZoneInfo("Europe/Amsterdam")
    )

    system_context = f"""
    You are a helpful AI assistant.

    Current date and time:
    {current_time.strftime("%A, %d %B %Y, %H:%M:%S")}

    Use this date and time when answering questions
    about today, tomorrow, yesterday, and future dates.
    Do not guess the current date.
    """

    full_prompt = f"""
    {system_context}

    User question: {request.prompt}

    Answer:
    """

    try:
        async with httpx.AsyncClient(timeout=180) as client:

            response = await client.post(
                f"{OLLAMA_URL}/api/generate",
                json={
                    "model": MODEL,
                    "prompt": full_prompt,
                    "stream": False
                },
            )

            response.raise_for_status()

            return response.json()

    except httpx.HTTPError as exc:

        raise HTTPException(
            status_code=502,
            detail=f"Ollama request failed: {exc}"
        )


STATIC_DIR = Path(__file__).parent / "static"

app.mount(
    "/static",
    StaticFiles(directory=STATIC_DIR),
    name="static"
)


@app.get("/")
async def home():
    return FileResponse(STATIC_DIR / "index.html")
