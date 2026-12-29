const fs = require("node:fs");
const path = require("node:path");

async function format() {
  const [, , snapshot, filepath] = process.argv;
  const prettier = require(path.join(__dirname, "../../../../js/node_modules/prettier"));
  const source = fs.readFileSync(snapshot, "utf8").replace(/\r\n/g, "\n");
  const options = await prettier.resolveConfig(filepath, { editorconfig: true });
  const result = await prettier.format(source, { ...options, filepath, endOfLine: "lf" });
  process.stdout.write(result === source ? "UNCHANGED" : "OK\n" + result);
}

format().catch((error) => {
  process.stderr.write(error.message);
  process.exitCode = 1;
});
