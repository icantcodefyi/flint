const fs = require("node:fs");
const { generateSystemPrompt } = require("@openuidev/lang-core");
const resources = "Sources/FlintKit/Resources";
const library = JSON.parse(fs.readFileSync(resources + "/spec.json", "utf8"));
const string = { type: "string" };
const number = { type: "number" };
const object = { type: "object" };
const target = { provider: string, endpoint: string };
const tool = (name, description, properties, required) => ({
  name, description, annotations: { readOnlyHint: true },
  inputSchema: { type: "object", properties, required },
  outputSchema: { type: "object", properties: {
    count: number, rows: { type: "array", items: object }, item: object, cost: string
  } }
});
const tools = [
  ...(library.tools ?? []),
  tool("monid_discover", "Search read-only data sources.", { query: string, limit: number }, ["query"]),
  tool("monid_inspect", "List an endpoint’s input fields and price.", target, Object.keys(target)),
  tool("monid_run", "Fetch live data from a read-only endpoint.", { ...target, input: object }, [...Object.keys(target), "input"])
];
const prompt = generateSystemPrompt({ library, promptOptions: { tools } });
fs.writeFileSync(resources + "/openui-prompt.txt", prompt);
