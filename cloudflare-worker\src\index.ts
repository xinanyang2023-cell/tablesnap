export interface Env {
  GEMINI_API_KEY: string;
  APP_CLIENT_TOKEN?: string;
}

interface ExtractRequest {
  imageBase64: string;
  mode: "table" | "text";
  locale?: string;
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (request.method === "GET" && url.pathname === "/health") {
      return Response.json({ ok: true, service: "tablesnap-api" });
    }

    if (request.method !== "POST" || url.pathname !== "/api/extract") {
      return new Response("Not Found", { status: 404 });
    }

    if (env.APP_CLIENT_TOKEN) {
      const auth = request.headers.get("Authorization") ?? "";
      if (auth !== `Bearer ${env.APP_CLIENT_TOKEN}`) {
        return new Response("Unauthorized", { status: 401 });
      }
    }

    try {
      const body = (await request.json()) as ExtractRequest;
      if (!body.imageBase64) {
        return Response.json({ error: "Missing imageBase64" }, { status: 400 });
      }

      const systemInstruction =
        body.mode === "table"
          ? `You are a precision document-to-spreadsheet extractor. Analyze the image and extract the table into strict JSON:
{
  "title": "Short descriptive title (max 32 chars)",
  "hasHeaderRow": true,
  "rows": [["Col1", "Col2"], ["Val1", "Val2"]],
  "text": "Clean plain text version"
}
Preserve all numbers, currency symbols, dates, and column alignment accurately. Keep every row the same column length. Return ONLY valid JSON.`
          : `You are a precision OCR document extractor. Extract all readable text from the image with clean paragraphs and structure into strict JSON:
{
  "title": "Short descriptive title (max 32 chars)",
  "hasHeaderRow": false,
  "rows": [[""]],
  "text": "Clean extracted text with preserved paragraphs"
}
Return ONLY valid JSON.`;

      const geminiURL = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${env.GEMINI_API_KEY}`;

      const geminiResp = await fetch(geminiURL, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          contents: [
            {
              parts: [
                { text: systemInstruction },
                {
                  inline_data: {
                    mime_type: "image/jpeg",
                    data: body.imageBase64,
                  },
                },
              ],
            },
          ],
          generationConfig: {
            responseMimeType: "application/json",
            temperature: 0.1,
          },
        }),
      });

      if (!geminiResp.ok) {
        const errText = await geminiResp.text();
        return Response.json({ error: "Upstream error", detail: errText }, { status: 502 });
      }

      const data = (await geminiResp.json()) as {
        candidates?: Array<{ content?: { parts?: Array<{ text?: string }> } }>;
      };
      const rawJson = data.candidates?.[0]?.content?.parts?.[0]?.text;
      if (!rawJson) {
        return Response.json({ error: "Empty model output" }, { status: 502 });
      }

      const parsed = JSON.parse(rawJson);
      return Response.json(parsed);
    } catch (err) {
      return Response.json(
        { error: "Extraction failed", message: err instanceof Error ? err.message : String(err) },
        { status: 500 }
      );
    }
  },
};
