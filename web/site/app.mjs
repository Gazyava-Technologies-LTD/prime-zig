const $ = selector => document.querySelector(selector);
const size = $("#size");
let imageUrl;
for (const form of document.forms) {
  const button = form.querySelector("button");
  const label = button.textContent;
  const output = form.querySelector("output");
  let active, deadline;
  function stop(text, error = false) {
    active?.terminate();
    active = null;
    clearTimeout(deadline);
    button.textContent = label;
    output.classList.toggle("error", error);
    output.textContent = text;
  }
  function run() {
    stop("Calculating…");
    const worker = active = new Worker(new URL("worker.mjs", import.meta.url), { type: "module" });
    button.textContent = "Cancel";
    deadline = setTimeout(() => stop("Time limit reached. Try a smaller input.", true), 30000);
    worker.onerror = () => stop("Could not load the worker. Serve the site over HTTP.", true);
    worker.onmessage = ({ data }) => {
      if (worker !== active) return;
      stop(data.error || data.message, Boolean(data.error));
      if (data.svg) {
        if (imageUrl) URL.revokeObjectURL(imageUrl);
        imageUrl = URL.createObjectURL(new Blob([data.svg], { type: "image/svg+xml" }));
        $("#plot").src = $("#download").href = imageUrl;
        $("#download").hidden = false;
      }
    };
    worker.postMessage({ kind: form.id, ...Object.fromEntries(new FormData(form)) });
  }
  form.onsubmit = event => {
    event.preventDefault();
    if (active) stop("Cancelled.");
    else run();
  };
  form.oninput = () => {
    stop("");
    if (form.id === "spiral") {
      $("#width").textContent = size.value;
      $("#download").hidden = true;
    }
  };
  if (form.id === "spiral") size.onchange = run;
  run();
}

const tabs = document.querySelectorAll("#languages button");
tabs.forEach((tab, i) => tab.onclick = () => {
  tabs.forEach(item => item.setAttribute("aria-pressed", item === tab));
  document.querySelectorAll("#install article").forEach((item, j) => item.hidden = i !== j);
});

const median = values => values ? [...values].sort((a,b) => a-b)[3].toLocaleString("en-US") : "—";
const runs = $("#runs");
function addRun(title, rows, url) {
  const option = new Option(title);
  runs.add(option);
  option.render = () => {
    $("#raw").href = url;
    const table = $("table");
    table.tHead.replaceChildren();
    table.tBodies[0].replaceChildren();
    const header = table.tHead.insertRow();
    for (const title of ["Operation", ...Object.keys(rows)]) {
      const th = document.createElement("th");
      th.textContent = title;
      header.append(th);
    }
    const columns = Object.values(rows);
    for (const name of new Set(columns.flatMap(Object.keys))) {
      const row = table.tBodies[0].insertRow();
      row.insertCell().textContent = name;
      for (const column of columns) row.insertCell().textContent = median(column[name]);
    }
  };
  if (runs.length === 1) option.render();
}
runs.onchange = () => runs.selectedOptions[0].render();
const history = await (await fetch("history.json")).json();
for (const run of history) addRun(run.title, run.rows, "history.json");
const reports = await (await fetch("reports.json")).json();
if (reports) {
  const { comparison, gmp, revision } = reports;
  addRun("CI · " + revision, { [comparison.revision.slice(0, 8)]: comparison.baseline, [revision]: comparison.candidate }, "reports.json");
  addRun("CI · GMP", { "ns/op": gmp }, "reports.json");
  runs.selectedIndex = runs.length - 2;
  runs.onchange();
  $("#coverage img").src = "coverage/badge.svg";
  $("#coverage").hidden = false;
}
