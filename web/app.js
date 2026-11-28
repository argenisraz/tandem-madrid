const API = window.APP_CONFIG.apiUrl;

const $ = (id) => document.getElementById(id);

async function api(path, options) {
  const res = await fetch(`${API}${path}`, {
    headers: { "Content-Type": "application/json" },
    ...options,
  });
  if (!res.ok) throw new Error(`${res.status} ${res.statusText}`);
  return res.json();
}

function profileItem(p) {
  const li = document.createElement("li");
  const title = document.createElement("strong");
  title.textContent = `${p.name} (${p.country})`;
  const langs = document.createElement("span");
  langs.textContent = ` teaches ${p.offers} · wants ${p.wants}`;
  li.append(title, langs);
  if (p.about) {
    const about = document.createElement("p");
    about.textContent = p.about;
    li.append(about);
  }
  return li;
}

async function loadMessage() {
  try {
    const data = await api("/api/message");
    $("message").textContent = data.message;
    $("version").textContent = data.version;
  } catch (err) {
    $("message").textContent = `Cannot reach the API (${err.message})`;
  }
}

async function loadProfiles() {
  const list = $("profiles");
  list.replaceChildren();
  const profiles = await api("/api/profiles");
  for (const p of profiles) {
    const li = profileItem(p);
    li.classList.add("clickable");
    li.addEventListener("click", () => loadMatches(p));
    list.append(li);
  }
}

async function loadMatches(profile) {
  $("matches-for").textContent = `Matches for ${profile.name}:`;
  const list = $("matches");
  list.replaceChildren();
  const matches = await api(`/api/profiles/${profile.id}/matches`);
  if (matches.length === 0) {
    const li = document.createElement("li");
    li.textContent = "No matches yet.";
    list.append(li);
  }
  for (const m of matches) list.append(profileItem(m));
}

$("profile-form").addEventListener("submit", async (event) => {
  event.preventDefault();
  const form = event.target;
  const body = Object.fromEntries(new FormData(form));
  try {
    await api("/api/profiles", { method: "POST", body: JSON.stringify(body) });
    $("form-status").textContent = "Profile created.";
    form.reset();
    await loadProfiles();
  } catch (err) {
    $("form-status").textContent = `Error: ${err.message}`;
  }
});

loadMessage();
loadProfiles().catch(() => {});
