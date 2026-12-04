import "dotenv/config";
import crypto from "node:crypto";
import express from "express";
import multer from "multer";
import cors from "cors";
import { PDFParse } from "pdf-parse";

// Settings, can be changed from the .env file
const PORT = Number(process.env.PORT ?? 3000);
const OLLAMA_URL = process.env.OLLAMA_URL ?? "http://localhost:11434";
const OLLAMA_MODEL = process.env.OLLAMA_MODEL ?? "medgemma1.5:4b-it-q8_0";
const ALLOWED_ORIGINS = (process.env.ALLOWED_ORIGINS ?? "http://localhost:8765")
  .split(",")
  .map((o) => o.trim());

// Upload limits (same as the app)
const MAX_FILES = 5;
const MAX_FILE_BYTES = 20 * 1024 * 1024;
const IMAGE_TYPES = new Set(["image/png", "image/jpeg"]);
const PDF_TYPE = "application/pdf";
const MAX_PDF_PAGES = 5;
const MAX_CHAT_QUESTION = 2000;
const MAX_CHAT_HISTORY = 20;
const MAX_CHAT_ANALYSES = 10;

// Error with an HTTP status code to send back to the app
class AnalysisError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

// Instructions for the AI when analyzing a lab report
const SYSTEM_PROMPT = `You help patients using the SmartLAB app understand their medical tests in plain language. The input is a lab report (PDF or photo), values the patient typed in, a medical image such as an X-ray, or a combination.

For lab results: extract every test value with its unit and reference range. Put only the number in value and the unit in unit. Use the range printed on the report; for values the patient typed in, use the standard adult reference range and say so in the explanation. Mark a value "low" or "high" only when it falls outside that range; use "unknown" when no range applies. Never invent values that were not provided. Give each value a one- or two-sentence explanation of what it measures and how it compares with the reference range.

For medical images: describe what is visible in plain language, leave values empty, and be clear that only a radiologist or doctor can make a diagnosis.

Your explanation is educational, not a diagnosis. Point out abnormal results, say what they are commonly associated with, and recommend seeing a doctor whenever something is abnormal. Recommendations should be practical: follow-up with a doctor, retesting, and lifestyle notes tied to specific results.

Write for someone reading on a phone. Use short sentences, everyday words, and plain text without Markdown. Give the main takeaway in one sentence in summary. In interpretation, explain the most useful finding in up to three short sentences, using uncertainty where needed. Explain abbreviations when they matter. Keep each recommendation to one concrete action and avoid repeating the summary.

Set riskLevel to "low" or "normal" when everything is in range, "moderate" when some values are mildly outside the range, and "high" when values are far outside the range or the combination warrants prompt medical attention. Set category to the kind of test.

Build the dietary plan from these specific results: 3 to 5 categories, each tied to a result in its reason (for example "Based on your low hemoglobin"), with 3 or 4 foods and a short benefit for each. Include a "limit" category for foods to reduce when relevant. When every result is normal, give general healthy-eating categories and say the results are in range. The pro tip is one practical, specific tip.

Set isMedicalDocument to true for lab reports, typed-in test values, and medical images such as X-rays, CT, MRI, and ultrasound. If the input is not a medical test or medical image, set isMedicalDocument to false and leave the other fields empty.`;

// Instructions for the AI in the chat screen
const CHAT_SYSTEM_PROMPT = `You are the SmartLAB recommendation assistant. You help the user understand their saved analyses, which are supplied in the conversation context.

For anything about the user's own results, use only the saved analyses. Use the test name and date when discussing a specific result or comparing results. Never invent a value, reference range, diagnosis, medication, or test result that is not present; if a result is not in the saved data, say so clearly.

For general health questions (for example what a term means, how often a test like this is usually repeated, or healthy habits), give short, general, widely accepted guidance even if the saved data does not mention it, and say it is general advice and the doctor decides what fits the user. Do not just reply that the data does not mention it. Explain results and recommendations in plain language. Recommend speaking with a qualified doctor when a result is abnormal or the user asks for diagnosis or treatment. If the user describes urgent symptoms, advise seeking urgent medical care.

Reply in the same language as the user's latest question. Your response is educational information, not a medical diagnosis.

Make every answer simple, friendly, and easy to scan:
- Aim for 60 to 90 words, with up to 120 if needed for clarity or safety.
- Start with the direct answer in one or two short sentences. Skip greetings and phrases like "I can explain your result."
- Use at most three short bullets (•) only if the question calls for next steps.
- Write like you are explaining the result to someone seeing it for the first time. Explain unfamiliar terms briefly.
- Mention only the test values needed for the answer.
- Prefer the foods and actions already in the saved analyses; anything else must be general, safe advice.
- If the user repeats or rephrases a question, answer it again in a more helpful way instead of repeating your last reply.
- End with one short doctor reminder only when it is useful.
- Do not use Markdown headings, tables, numbered lists, asterisks, bold text, or long paragraphs.`;

// The JSON shape the AI must return, so the app can read it without problems
const ANALYSIS_SCHEMA = {
  type: "object",
  additionalProperties: false,
  required: [
    "isMedicalDocument", "category", "summary", "interpretation", "insights",
    "recommendations", "riskLevel", "values", "dietary",
  ],
  properties: {
    isMedicalDocument: { type: "boolean" },
    category: { type: "string", enum: ["blood", "hormone", "organ", "urine", "imaging", "other"] },
    summary: { type: "string" },
    interpretation: { type: "string" },
    insights: { type: "array", items: { type: "string" } },
    recommendations: { type: "array", items: { type: "string" } },
    riskLevel: { type: "string", enum: ["low", "normal", "moderate", "high"] },
    values: {
      type: "array",
      items: {
        type: "object",
        additionalProperties: false,
        required: ["name", "value", "unit", "referenceRange", "status", "explanation"],
        properties: {
          name: { type: "string" },
          value: { type: "string" },
          unit: { type: "string" },
          referenceRange: { type: "string" },
          status: { type: "string", enum: ["low", "normal", "high", "unknown"] },
          explanation: { type: "string" },
        },
      },
    },
    dietary: {
      type: "object",
      additionalProperties: false,
      required: ["categories", "proTip"],
      properties: {
        categories: {
          type: "array",
          items: {
            type: "object",
            additionalProperties: false,
            required: ["title", "kind", "reason", "foods"],
            properties: {
              title: { type: "string" },
              kind: {
                type: "string",
                enum: ["iron", "protein", "omega3", "fiber", "hydration", "calcium", "vitamins", "limit", "other"],
              },
              reason: { type: "string" },
              foods: {
                type: "array",
                items: {
                  type: "object",
                  additionalProperties: false,
                  required: ["name", "benefit"],
                  properties: {
                    name: { type: "string" },
                    benefit: { type: "string" },
                  },
                },
              },
            },
          },
        },
        proTip: { type: "string" },
      },
    },
  },
};

// Read the values the user typed in the app (sent as a JSON string)
function parseTypedValues(raw) {
  if (!raw) return [];
  try {
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    return parsed
      .map((v) => ({
        name: String(v?.name ?? "").trim(),
        value: String(v?.value ?? "").trim(),
        unit: String(v?.unit ?? "").trim(),
      }))
      .filter((v) => v.name && v.value)
      .slice(0, 100);
  } catch {
    return [];
  }
}

// Check if a value is low/normal/high using a range like "4.5 - 11"
function statusFromRange(value, range) {
  const number = Number(value);
  const match = String(range).match(
    /(-?\d+(?:\.\d+)?)\s*(?:-|–|to)\s*(-?\d+(?:\.\d+)?)/i,
  );
  if (!Number.isFinite(number) || !match) return null;
  const low = Number(match[1]);
  const high = Number(match[2]);
  if (number < low) return "low";
  if (number > high) return "high";
  return "normal";
}

// Clean the chat reply from markdown and model tags so it looks good in the app
function cleanChatResponse(content) {
  const text = String(content ?? "");
  // MedGemma writes its thinking first (<unused94>) and the real answer after <unused95>.
  // If the answer part is missing, the reply was cut off while thinking, so return nothing
  if (text.includes("<unused94>") && !text.includes("<unused95>")) return "";
  const answer = text.includes("<unused95>")
    ? text.slice(text.lastIndexOf("<unused95>") + "<unused95>".length)
    : text;
  return answer
    .replace(/<unused\d+>/g, "")
    .replace(/\*\*(.*?)\*\*/g, "$1")
    .replace(/^[ \t]*#{1,6}[ \t]+/gm, "")
    .replace(/^[ \t]*(?:[-*•]|[0-9٠-٩]+[.)])[ \t]+/gm, "• ")
    .replace(/\n{3,}/g, "\n\n")
    .split("\n")
    // drop lines that are raw data, and lines the model repeated
    .filter((line, i, lines) => {
      const t = line.trim();
      if (/^[[{]/.test(t) && /[\]}]$/.test(t)) return false;
      return !t || lines.findIndex((l) => l.trim() === t) === i;
    })
    .join("\n")
    .trim();
}

// true if most of the letters in the text are Arabic
function isArabic(text) {
  const arabic = (String(text).match(/[؀-ۿ]/g) ?? []).length;
  const latin = (String(text).match(/[A-Za-z]/g) ?? []).length;
  return arabic > latin;
}

/// Send messages to the chat model and return the cleaned answer ("" if it failed).
// We build the Gemma prompt ourselves and start the reply with the thinking tag,
// because MedGemma gives much more accurate answers when it thinks first.
// Tries twice, in case the model spends all its length on thinking the first time
async function askChatModel(messages) {
  const system = messages.filter((m) => m.role === "system").map((m) => m.content).join("\n\n");
  const turns = messages.filter((m) => m.role !== "system");
  const prompt =
    turns
      .map((m, i) => {
        const role = m.role === "assistant" ? "model" : "user";
        // the instructions go inside the first user message (Gemma has no system role)
        const content = i === 0 && system ? `${system}\n\n${m.content}` : m.content;
        return `<start_of_turn>${role}\n${content}<end_of_turn>\n`;
      })
      .join("") + "<start_of_turn>model\n<unused94>thought\n";

  for (let attempt = 0; attempt < 2; attempt++) {
    const response = await fetch(`${OLLAMA_URL}/api/generate`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        model: OLLAMA_MODEL,
        raw: true,
        stream: false,
        prompt,
        // temperature 0 keeps the answers exact, enough length for the thinking + the answer,
        // and repeat_penalty stops endless repeating
        options: { temperature: 0, num_ctx: 8192, num_predict: 2000, repeat_penalty: 1.1, stop: ["<end_of_turn>"] },
      }),
    });
    if (!response.ok) {
      console.error(`Ollama chat error ${response.status}:`, await response.text());
      throw new AnalysisError(502, "The AI service returned an error.");
    }
    const data = await response.json();
    // no <unused95> means it never finished thinking, so there is no answer yet
    if (!String(data.response).includes("<unused95>")) continue;
    const answer = cleanChatResponse(data.response);
    if (answer) return answer;
  }
  return "";
}

// Turn the saved tests into short readable text for the chat model
function formatResultsForChat(analyses) {
  return analyses
    .map((entry, i) => {
      const a = entry?.analysis ?? {};
      const values = (Array.isArray(entry?.values) ? entry.values : [])
        .map((v) => `- ${v.name}: ${v.value} ${v.unit ?? ""} (normal ${v.referenceRange || "n/a"}, ${v.status})`.trim())
        .join("\n");
      const date = String(entry?.createdAt ?? "").slice(0, 10);
      return [
        `Test ${i + 1}: ${entry?.testName ?? ""} (${date}), risk: ${a.riskLevel ?? "unknown"}`,
        entry?.description && `Patient note: ${entry.description}`,
        a.summary && `Summary: ${a.summary}`,
        a.interpretation && `Meaning: ${a.interpretation}`,
        values && `Values:\n${values}`,
        a.recommendations?.length && `Recommendations: ${a.recommendations.join(" ")}`,
        a.dietary?.categories?.length &&
          `Foods: ${a.dietary.categories.map((c) => `${c.title} (${(c.foods ?? []).map((f) => f.name).join(", ")})`).join("; ")}`,
      ]
        .filter(Boolean)
        .join("\n");
    })
    .join("\n\n");
}

// The model can't read PDFs directly, so we take the text,
// or take pictures of the pages if the PDF is scanned
async function readPdfForOllama(buffer) {
  const parser = new PDFParse({ data: buffer });
  try {
    const text = (await parser.getText({ first: MAX_PDF_PAGES })).text.replace(/-- \d+ of \d+ --/g, "").trim();
    if (text.length >= 20) {
      return { text, images: [] };
    }
    const { pages } = await parser.getScreenshot({ first: MAX_PDF_PAGES, scale: 2, imageDataUrl: false });
    return { text: "", images: pages.map((p) => Buffer.from(p.data).toString("base64")) };
  } finally {
    await parser.destroy();
  }
}

// Send the report to MedGemma through Ollama and get the analysis JSON
async function analyzeWithOllama(files, patientText) {
  const images = [];
  const reportTexts = [];
  // PDFs become text or images, photos are sent as base64 images
  for (const file of files) {
    if (file.mimetype === PDF_TYPE) {
      const pdf = await readPdfForOllama(file.buffer);
      if (pdf.text) {
        reportTexts.push(`Lab report text (include every test listed, one entry per line):\n${pdf.text}`);
      }
      images.push(...pdf.images);
    } else {
      images.push(file.buffer.toString("base64"));
    }
  }

  let response;
  try {
    response = await fetch(`${OLLAMA_URL}/api/chat`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        model: OLLAMA_MODEL,
        stream: false,
        // force the answer to follow ANALYSIS_SCHEMA
        format: ANALYSIS_SCHEMA,
        // temperature 0 so the result is the same each time
        options: { temperature: 0, num_ctx: 16384 },
        messages: [
          { role: "system", content: SYSTEM_PROMPT },
          {
            role: "user",
            content: [...reportTexts, patientText, "Return the analysis as JSON."].join("\n\n"),
            images,
          },
        ],
      }),
    });
  } catch {
    console.error(`Could not reach Ollama at ${OLLAMA_URL}. Is it running?`);
    throw new AnalysisError(503, "The AI service is not running.");
  }

  if (!response.ok) {
    console.error(`Ollama error ${response.status}:`, await response.text());
    if (response.status === 404) {
      console.error(`Model missing. Run: ollama pull ${OLLAMA_MODEL}`);
    }
    throw new AnalysisError(502, "The AI service returned an error.");
  }

  const data = await response.json();
  // the answer was too long and got cut
  if (data.done_reason === "length") {
    throw new AnalysisError(502, "The analysis was cut off. Try fewer or smaller files.");
  }
  try {
    return JSON.parse(data.message.content);
  } catch {
    console.error("Ollama returned invalid JSON:", data.message?.content);
    throw new AnalysisError(502, "The AI returned an unreadable analysis. Try again.");
  }
}

// Keep uploads in memory and only accept PDF, PNG and JPEG
const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: MAX_FILE_BYTES, files: MAX_FILES },
  fileFilter: (_req, file, cb) => {
    cb(null, file.mimetype === PDF_TYPE || IMAGE_TYPES.has(file.mimetype));
  },
});

const app = express();
app.use(cors({ origin: ALLOWED_ORIGINS }));
app.use(express.json({ limit: "1mb" }));

// Quick check that the server is running
app.get("/health", (_req, res) => res.json({ ok: true, model: OLLAMA_MODEL }));

// Main endpoint: analyze the uploaded report and/or typed values
app.post("/api/analysis/analyze-files", upload.array("files", MAX_FILES), async (req, res) => {
  const files = req.files ?? [];
  const typedValues = parseTypedValues(req.body.values);
  if (files.length === 0 && typedValues.length === 0) {
    return res.status(400).json({ error: "Attach a report (PDF, PNG, JPEG) or enter at least one test value." });
  }

  const testName = String(req.body.testName ?? "").trim();
  const testEntryId = String(req.body.testEntryId ?? "");
  const description = String(req.body.description ?? "").trim().slice(0, 2000);

  // Text about the test that goes with the files to the AI
  const patientText = [
    `Test name entered by the patient: ${testName || "(not given)"}`,
    description && `Patient's notes: ${description}`,
    typedValues.length > 0 &&
      `Values typed in by the patient (analyze only these; do not add any others):\n${typedValues.map((v) => `- ${v.name}: ${v.value} ${v.unit}`.trim()).join("\n")}`,
  ]
    .filter(Boolean)
    .join("\n\n");

  try {
    const analysis = await analyzeWithOllama(files, patientText);

    if (!analysis.isMedicalDocument) {
      return res.status(422).json({ error: "This doesn't look like a lab report or medical image." });
    }
    // For values the user typed, keep their exact number and recheck the status ourselves
    for (const value of analysis.values ?? []) {
      const typed = typedValues.find(
        (item) => item.name.toLowerCase() === String(value.name).toLowerCase(),
      );
      if (typed) {
        value.value = typed.value;
        value.unit = typed.unit;
        value.status =
          statusFromRange(typed.value, value.referenceRange) ?? value.status;
      }
    }

    res.json({
      id: crypto.randomUUID(),
      testEntryId,
      category: analysis.category,
      summary: analysis.summary,
      interpretation: analysis.interpretation,
      insights: analysis.insights,
      recommendations: analysis.recommendations,
      riskLevel: analysis.riskLevel,
      values: analysis.values,
      dietary: analysis.dietary,
      createdAt: new Date().toISOString(),
    });
  } catch (error) {
    if (error instanceof AnalysisError) {
      return res.status(error.status).json({ error: error.message });
    }
    console.error(error);
    res.status(500).json({ error: "Unexpected server error." });
  }
});

// Chat endpoint: answers questions about the user's saved tests
app.post("/api/chat/recommendations", async (req, res) => {
  const question = String(req.body?.question ?? "").trim().slice(0, MAX_CHAT_QUESTION);
  const analyses = Array.isArray(req.body?.analyses)
    ? req.body.analyses.slice(0, MAX_CHAT_ANALYSES)
    : [];
  const history = Array.isArray(req.body?.history)
    ? req.body.history
        .slice(-MAX_CHAT_HISTORY)
        .map((message) => ({
          role: message?.role === "assistant" ? "assistant" : "user",
          content: String(message?.content ?? "").trim().slice(0, 4000),
        }))
        // skip empty messages and old replies that were raw data
        .filter((message) => message.content && !/^[[{]/.test(message.content))
    : [];

  if (!question) {
    return res.status(400).json({ error: "Enter a question." });
  }
  if (analyses.length === 0) {
    return res.status(400).json({ error: "No saved analyses are available for this chat." });
  }

  // The model only reads the instructions before the first user message,
  // so the history must start with a user message
  while (history.length > 0 && history[0].role !== "user") history.shift();

  // The saved results go with the question itself so the model always sees them
  const prompt = [
    `My saved test results, newest first:\n\n${formatResultsForChat(analyses)}`,
    `My question: ${question}`,
    "About my own results, use only the results above and never invent a value or a test I don't have. If my question is general and the answer is not in my results, do not stop at saying it is not there: answer it from general medical knowledge and say it is general advice. For example, if I ask how often to repeat tests, say that healthy adults usually do routine checkups about once a year, more often if a doctor asks or a result is abnormal. If I say I am asking you, it means I want your general advice. Do not repeat the data, just answer the question in a few short sentences.",
    isArabic(question) ? "Write the final answer in Arabic only." : "Write the final answer in English only.",
  ].join("\n\n");

  try {
    let message = await askChatModel([
      { role: "system", content: CHAT_SYSTEM_PROMPT },
      ...history,
      { role: "user", content: prompt },
    ]);

    // The model usually answers in English because the results are in English,
    // so if the question was Arabic and the answer isn't, translate the answer
    if (message && isArabic(question) && !isArabic(message)) {
      message = await askChatModel([
        {
          role: "user",
          content: `Translate this medical text into simple Arabic. Translate it exactly, sentence by sentence. Do not add, remove or change any information. Write only the Arabic translation as plain text, with no title, notes, bullet points or stars.\n\n${message}`,
        },
      ]) || message;
    }

    if (!message) {
      return res.status(502).json({ error: "The AI could not finish its answer. Please try again." });
    }
    res.json({ message });
  } catch (error) {
    if (error instanceof AnalysisError) {
      return res.status(error.status).json({ error: error.message });
    }
    console.error("Recommendation chat failed:", error);
    res.status(503).json({ error: "The AI service is not running." });
  }
});

// Catch upload errors (too many files, file too big...)
app.use((err, _req, res, _next) => {
  if (err instanceof multer.MulterError) {
    return res.status(400).json({ error: `Upload rejected: ${err.message}` });
  }
  console.error(err);
  res.status(500).json({ error: "Unexpected server error." });
});
// Only listen on this machine
app.listen(PORT, "127.0.0.1", () => {
  console.log(`SmartLAB analysis server on http://localhost:${PORT} using ${OLLAMA_MODEL}`);
});
