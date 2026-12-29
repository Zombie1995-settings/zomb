const fs = require("node:fs");
const path = require("node:path");
const { createRequire } = require("node:module");

const file = path.resolve(process.argv[2]);
const dir = path.dirname(file);
const clean = text => String(text).replace(/[\r\n\t]+/g, " ");

async function check() {
    const ts = require(path.join(process.env.APPDATA, "npm/node_modules/typescript"));
    const text = ts.sys.readFile(file);
    if (text === undefined) throw new Error("Cannot read " + file);
    const lines = text.split(/\r\n?|\n/);

    // TypeScript and ESLint use UTF-16 offsets. Micro counts characters.
    function report(kind, row, start, end, message) {
        const line = lines[row] || "";
        const column = n => Array.from(line.slice(0, n)).length;
        const left = column(start);
        const right = Math.max(left + 1, column(end));
        console.log(kind, row, left, right, clean(message));
    }

    const js = /\.[cm]?jsx?$/i.test(file);
    const config = js
        ? ts.findConfigFile(dir, ts.sys.fileExists, "jsconfig.json")
            || ts.findConfigFile(dir, ts.sys.fileExists, "tsconfig.json")
        : ts.findConfigFile(dir, ts.sys.fileExists, "tsconfig.json");
    let options = {
        target: ts.ScriptTarget.ESNext,
        module: ts.ModuleKind.ESNext,
        moduleResolution: ts.ModuleResolutionKind.Bundler,
        jsx: ts.JsxEmit.Preserve,
    };
    let roots = [file];
    if (config) {
        const parsed = ts.getParsedCommandLineOfConfigFile(config, {}, {
            ...ts.sys,
            onUnRecoverableConfigFileDiagnostic(d) {
                throw new Error(ts.flattenDiagnosticMessageText(d.messageText, " "));
            },
        });
        options = parsed.options;
        roots = [...new Set([...parsed.fileNames, file])];
    }
    const source = ts.createSourceFile(file, text, ts.ScriptTarget.Latest, true);
    let diagnostics = source.parseDiagnostics;
    if (!js || options.checkJs || /^\s*\/\/\s*@ts-check\b/m.test(text)) {
        const program = ts.createProgram(roots, { ...options, allowJs: true, noEmit: true });
        const current = program.getSourceFile(file);
        if (!current) throw new Error("TypeScript could not load " + file);
        diagnostics = program.getSyntacticDiagnostics(current)
            .concat(program.getSemanticDiagnostics(current));
    }
    for (const d of diagnostics) {
        const offset = d.start ?? 0;
        const { line, character } = source.getLineAndCharacterOfPosition(offset);
        report(d.category === ts.DiagnosticCategory.Error ? "E" : "W", line,
            character, character + (d.length || 1),
            "TS" + d.code + ": " + ts.flattenDiagnosticMessageText(d.messageText, " "));
    }

    // ESLint can execute project configuration. Run it only on explicit request.
    if (process.argv[3] === "eslint") {
        const project = createRequire(file);
        try {
            project.resolve("eslint");
        } catch {
            throw new Error("ESLint is not installed in this project");
        }
        const { ESLint } = project("eslint");
        const eslint = new ESLint({ cwd: dir });
        const [result] = await eslint.lintText(text, { filePath: file, warnIgnored: true });
        for (const m of result.messages) {
            const col = (m.column || 1) - 1;
            report(m.severity === 2 ? "E" : "W", (m.line || 1) - 1, col,
                m.endLine === m.line && m.endColumn ? m.endColumn - 1 : col + 1,
                (m.ruleId || "ESLint") + ": " + m.message);
        }
    }
    console.log("done");
}

check().catch(error => console.log("! jscheck: " + clean(error.message)));
