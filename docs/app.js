import { firebaseConfig, isFirebaseConfigured } from "./firebase-config.js";
import { initializeApp } from "https://www.gstatic.com/firebasejs/11.6.0/firebase-app.js";
import {
  getAuth,
  GoogleAuthProvider,
  signInWithPopup,
  signInWithRedirect,
  signOut,
  onAuthStateChanged
} from "https://www.gstatic.com/firebasejs/11.6.0/firebase-auth.js";
import {
  getFirestore,
  initializeFirestore,
  persistentLocalCache,
  persistentMultipleTabManager,
  collection,
  doc,
  setDoc,
  updateDoc,
  deleteDoc,
  getDocs,
  onSnapshot,
  query,
  orderBy,
  limit,
  startAfter,
  where,
  serverTimestamp
} from "https://www.gstatic.com/firebasejs/11.6.0/firebase-firestore.js";

const PAGE_SIZE = 20;
const SEARCH_BATCH_SIZE = 100;
const MAX_IMAGES = 4;
const MAX_IMAGE_DIM = 1024;
const MAX_DATA_URL_CHARS = 180000;
const DEMO_STORAGE_KEY = "pnrynote_demo_notes_v1";

const URL_REGEX = /https?:\/\/[^\s<>"')\]}]+/gi;
const TAG_REGEX = /(?:^|[\s(])#([a-zA-Z0-9_\u00C0-\u024F\u0E00-\u0E7F-]{1,40})/g;

// DOM elements
const topBar = document.querySelector(".top-bar");
const authView = document.getElementById("auth-view");
const appView = document.getElementById("app-view");
const searchBar = document.getElementById("search-bar");
const searchInput = document.getElementById("search-input");
const searchClear = document.getElementById("search-clear");
const searchDoneBtn = document.getElementById("search-done-btn");
const topUserBtn = document.getElementById("top-user-btn");
const topUserAvatar = document.getElementById("top-user-avatar");
const topUserIcon = document.getElementById("top-user-icon");
const floatingBar = document.getElementById("floating-bar");
const navHomeBtn = document.getElementById("nav-home-btn");
const navSearchBtn = document.getElementById("nav-search-btn");
const navPostBtn = document.getElementById("nav-post-btn");
const composeDialog = document.getElementById("compose-dialog");
const userDialog = document.getElementById("user-dialog");
const userDialogAvatar = document.getElementById("user-dialog-avatar");
const userDialogName = document.getElementById("user-dialog-name");
const userDialogEmail = document.getElementById("user-dialog-email");
const userSignOutBtn = document.getElementById("user-sign-out-btn");
const userMenu = document.getElementById("user-menu");
const googleSignInBtn = document.getElementById("google-signin-btn");
const authError = document.getElementById("auth-error");
const configWarning = document.getElementById("config-warning");
const demoModeBtn = document.getElementById("demo-mode-btn");
const demoBanner = document.getElementById("demo-banner");
const exitDemoBtn = document.getElementById("exit-demo-btn");
const offlineBanner = document.getElementById("offline-banner");
const themeToggle = document.getElementById("theme-toggle");

const composerDropzone = document.getElementById("composer-dropzone");
const composerForm = document.getElementById("composer-form");
const composerAvatar = document.getElementById("composer-avatar");
const composerText = document.getElementById("composer-text");
const composerPreviews = document.getElementById("composer-previews");
const composerHint = document.getElementById("composer-hint");
const imageInput = document.getElementById("image-input");
const attachImageBtn = document.getElementById("attach-image-btn");
const postBtn = document.getElementById("post-btn");

const tagFilters = document.getElementById("tag-filters");
const notesFeed = document.getElementById("notes-feed");
const feedLoading = document.getElementById("feed-loading");
const feedFooter = document.getElementById("feed-footer");
const feedSentinel = document.getElementById("feed-sentinel");
const loadMoreBtn = document.getElementById("load-more-btn");
const feedFooterStatus = document.getElementById("feed-footer-status");

const editDialog = document.getElementById("edit-dialog");
const editForm = document.getElementById("edit-form");
const editTextarea = document.getElementById("edit-textarea");
const deleteDialog = document.getElementById("delete-dialog");
const confirmDeleteBtn = document.getElementById("confirm-delete-btn");
const lightboxDialog = document.getElementById("lightbox-dialog");
const lightboxImg = document.getElementById("lightbox-img");
const lightboxOpenLink = document.getElementById("lightbox-open-link");
const toastContainer = document.getElementById("toast-container");

// State
const state = {
  configured: isFirebaseConfigured(firebaseConfig),
  demoMode: false,
  user: null,
  notes: [],
  pinnedNotes: [],
  liveNotes: [],
  olderNotes: [],
  tagMatchedNotes: [],
  lastCursorDoc: null,
  hasMore: false,
  isLoadingMore: false,
  isSearchingAll: false,
  searchDebounceTimer: null,
  fetchedTags: new Set(),
  hasLoadedOlderPages: false,
  demoVisibleCount: PAGE_SIZE,
  filterMode: "all", // "all" | "pinned"
  selectedTag: null,
  searchQuery: "",
  pendingImages: [], // { file, previewUrl }
  editingNoteId: null,
  deletingNoteId: null,
  unsubscribePinned: null,
  unsubscribeNotes: null,
  isPosting: false
};

let auth = null;
let db = null;

// --- Theme Management (Modern Web Guidance) ---
const colorSchemeMeta = document.querySelector('meta[name="color-scheme"]');
const darkMedia = window.matchMedia("(prefers-color-scheme: dark)");

function getStoredColorScheme() {
  try {
    return localStorage.getItem("color-scheme");
  } catch (_) {
    return null;
  }
}

function setStoredColorScheme(value) {
  try {
    if (value === null) {
      localStorage.removeItem("color-scheme");
    } else {
      localStorage.setItem("color-scheme", value);
    }
  } catch (_) {}
}

function toggleColorTheme() {
  const systemScheme = darkMedia.matches ? "dark" : "light";
  const currentRendered = getStoredColorScheme() ?? systemScheme;
  const target = currentRendered === "dark" ? "light" : "dark";

  if (target === systemScheme) {
    setStoredColorScheme(null);
    colorSchemeMeta.content = "light dark";
  } else {
    setStoredColorScheme(target);
    colorSchemeMeta.content = target;
  }
}

function applyThemeChoice(choice) {
  if (choice === "system") {
    setStoredColorScheme(null);
    colorSchemeMeta.content = "light dark";
  } else {
    setStoredColorScheme(choice);
    colorSchemeMeta.content = choice;
  }
  syncThemeChoiceUI();
}

function syncThemeChoiceUI() {
  const current = getStoredColorScheme() ?? "system";
  document.querySelectorAll("[data-theme-choice]").forEach((btn) => {
    btn.classList.toggle("active", btn.getAttribute("data-theme-choice") === current);
  });
}

const fontSizeSlider = document.getElementById("font-size-slider");
const fontSizeValue = document.getElementById("font-size-value");
const fontSizeDec = document.getElementById("font-size-dec");
const fontSizeInc = document.getElementById("font-size-inc");
const fontSizeReset = document.getElementById("font-size-reset");

function applyFontSizePx(px) {
  const clamped = Math.min(48, Math.max(12, Math.round(Number(px) || 16)));
  const sizeStr = `${clamped}px`;
  document.documentElement.style.setProperty("--note-font-size", sizeStr);
  try {
    localStorage.setItem("note-font-size", sizeStr);
  } catch (_) {}
  syncFontSizeUI(clamped);
}

function syncFontSizeUI(explicitPx = null) {
  let px = explicitPx;
  if (px === null) {
    try {
      const stored = localStorage.getItem("note-font-size");
      px = stored ? parseInt(stored, 10) : 16;
    } catch (_) {
      px = 16;
    }
  }
  if (!Number.isFinite(px) || px < 12 || px > 48) px = 16;
  fontSizeSlider.value = String(px);
  fontSizeValue.textContent = `${px}px`;
  fontSizeReset.hidden = px === 16;
  fontSizeDec.disabled = px <= 12;
  fontSizeInc.disabled = px >= 48;
}

themeToggle.addEventListener("click", toggleColorTheme);

document.querySelectorAll("[data-theme-choice]").forEach((btn) => {
  btn.addEventListener("click", () => {
    applyThemeChoice(btn.getAttribute("data-theme-choice"));
  });
});

fontSizeSlider.addEventListener("input", () => {
  applyFontSizePx(fontSizeSlider.value);
});

fontSizeDec.addEventListener("click", () => {
  applyFontSizePx(Number(fontSizeSlider.value) - 1);
});

fontSizeInc.addEventListener("click", () => {
  applyFontSizePx(Number(fontSizeSlider.value) + 1);
});

fontSizeReset.addEventListener("click", () => {
  applyFontSizePx(16);
});

syncThemeChoiceUI();
syncFontSizeUI();

window.addEventListener("storage", (event) => {
  if (event.key === "color-scheme") {
    colorSchemeMeta.content = event.newValue ?? "light dark";
    syncThemeChoiceUI();
  }
  if (event.key === "note-font-size" && event.newValue) {
    document.documentElement.style.setProperty("--note-font-size", event.newValue);
    syncFontSizeUI();
  }
});

// --- Dialog Light-Dismiss Fallback (Safari) ---
document.querySelectorAll("dialog").forEach((dialog) => {
  if (!("closedBy" in HTMLDialogElement.prototype)) {
    dialog.addEventListener("click", (event) => {
      if (event.target !== dialog) return;
      const rect = dialog.getBoundingClientRect();
      const inside =
        rect.top <= event.clientY &&
        event.clientY <= rect.top + rect.height &&
        rect.left <= event.clientX &&
        event.clientX <= rect.left + rect.width;
      if (!inside) dialog.close();
    });
  }
});

document.querySelectorAll("[data-close-dialog]").forEach((btn) => {
  btn.addEventListener("click", () => {
    const id = btn.getAttribute("data-close-dialog");
    document.getElementById(id)?.close();
  });
});

// --- Offline Indicator ---
function updateOnlineStatus() {
  offlineBanner.hidden = navigator.onLine;
}
window.addEventListener("online", updateOnlineStatus);
window.addEventListener("offline", updateOnlineStatus);
updateOnlineStatus();

// --- Parsers (matches iOS NoteParser) ---
function extractURLs(text) {
  const seen = new Set();
  const result = [];
  const matches = text.match(URL_REGEX) || [];
  for (let raw of matches) {
    // Trim trailing punctuation often attached in prose
    raw = raw.replace(/[.,;:!?]+$/, "");
    try {
      const parsed = new URL(raw);
      if (parsed.protocol === "http:" || parsed.protocol === "https:") {
        if (!seen.has(parsed.href)) {
          seen.add(parsed.href);
          result.push(parsed.href);
        }
      }
    } catch (_) {}
  }
  return result;
}

function extractTags(text) {
  const seen = new Set();
  const result = [];
  TAG_REGEX.lastIndex = 0;
  let match;
  while ((match = TAG_REGEX.exec(text)) !== null) {
    const tag = match[1].toLowerCase();
    if (!seen.has(tag)) {
      seen.add(tag);
      result.push(tag);
    }
  }
  return result;
}

function showToast(message) {
  const toast = document.createElement("div");
  toast.className = "toast";
  toast.textContent = message;
  toastContainer.appendChild(toast);
  setTimeout(() => toast.remove(), 2600);
}

function formatRelativeTime(date) {
  if (!(date instanceof Date) || Number.isNaN(date.getTime())) return "Just now";
  const diffSec = Math.floor((Date.now() - date.getTime()) / 1000);
  if (diffSec < 60) return "Just now";
  const diffMin = Math.floor(diffSec / 60);
  if (diffMin < 60) return `${diffMin}m`;
  const diffHr = Math.floor(diffMin / 60);
  if (diffHr < 24) return `${diffHr}h`;
  const diffDay = Math.floor(diffHr / 24);
  if (diffDay < 7) return `${diffDay}d`;
  return date.toLocaleDateString(undefined, { month: "short", day: "numeric" });
}

// --- Image Compression ---
async function compressImageToDataURL(file) {
  const bitmap = await createImageBitmap(file);
  try {
    const dimensions = [MAX_IMAGE_DIM, 768, 512];
    const qualities = [0.75, 0.6, 0.45, 0.35];
    let smallest = "";

    for (const maxDim of dimensions) {
      const scale = Math.min(1, maxDim / Math.max(bitmap.width, bitmap.height));
      const width = Math.max(1, Math.round(bitmap.width * scale));
      const height = Math.max(1, Math.round(bitmap.height * scale));

      const canvas = document.createElement("canvas");
      canvas.width = width;
      canvas.height = height;
      const ctx = canvas.getContext("2d");
      ctx.drawImage(bitmap, 0, 0, width, height);

      for (const quality of qualities) {
        const dataUrl = canvas.toDataURL("image/jpeg", quality);
        if (!smallest || dataUrl.length < smallest.length) {
          smallest = dataUrl;
        }
        if (dataUrl.length <= MAX_DATA_URL_CHARS) {
          return dataUrl;
        }
      }
    }
    return smallest;
  } finally {
    bitmap.close();
  }
}

// --- Composer Image Handling ---
function addPendingImages(files) {
  const imageFiles = Array.from(files).filter((f) => f.type.startsWith("image/"));
  if (imageFiles.length === 0) return;

  const remaining = MAX_IMAGES - state.pendingImages.length;
  if (remaining <= 0) {
    showToast(`Maximum ${MAX_IMAGES} images per note`);
    return;
  }

  for (const file of imageFiles.slice(0, remaining)) {
    const previewUrl = URL.createObjectURL(file);
    state.pendingImages.push({ file, previewUrl });
  }
  renderComposerPreviews();
  updateComposerHint();
}

function clearPendingImages() {
  for (const item of state.pendingImages) {
    URL.revokeObjectURL(item.previewUrl);
  }
  state.pendingImages = [];
  renderComposerPreviews();
}

function renderComposerPreviews() {
  composerPreviews.replaceChildren();
  composerPreviews.hidden = state.pendingImages.length === 0;

  state.pendingImages.forEach((item, index) => {
    const wrap = document.createElement("div");
    wrap.className = "preview-item";

    const img = document.createElement("img");
    img.src = item.previewUrl;
    img.alt = `Attachment ${index + 1}`;

    const removeBtn = document.createElement("button");
    removeBtn.type = "button";
    removeBtn.className = "preview-remove";
    removeBtn.setAttribute("aria-label", "Remove image");
    removeBtn.textContent = "×";
    removeBtn.addEventListener("click", () => {
      URL.revokeObjectURL(item.previewUrl);
      state.pendingImages.splice(index, 1);
      renderComposerPreviews();
      updateComposerHint();
    });

    wrap.append(img, removeBtn);
    composerPreviews.appendChild(wrap);
  });
}

function updateComposerHint() {
  const text = composerText.value;
  const tags = extractTags(text);
  const urls = extractURLs(text);
  const parts = [];
  if (urls.length > 0) parts.push(`${urls.length} link${urls.length > 1 ? "s" : ""}`);
  if (tags.length > 0) parts.push(`${tags.length} tag${tags.length > 1 ? "s" : ""}`);
  if (state.pendingImages.length > 0) {
    parts.push(`${state.pendingImages.length}/${MAX_IMAGES} image${state.pendingImages.length > 1 ? "s" : ""}`);
  }
  composerHint.textContent = parts.join(" · ");
  postBtn.disabled = state.isPosting || (text.trim().length === 0 && state.pendingImages.length === 0);
}

attachImageBtn.addEventListener("click", () => imageInput.click());
imageInput.addEventListener("change", () => {
  if (imageInput.files) addPendingImages(imageInput.files);
  imageInput.value = "";
});

composerText.addEventListener("input", updateComposerHint);
composerText.addEventListener("keydown", (event) => {
  if ((event.metaKey || event.ctrlKey) && event.key === "Enter") {
    event.preventDefault();
    composerForm.requestSubmit();
  }
});

composerText.addEventListener("paste", (event) => {
  const items = event.clipboardData?.items;
  if (!items) return;
  const files = [];
  for (const item of items) {
    if (item.kind === "file" && item.type.startsWith("image/")) {
      const file = item.getAsFile();
      if (file) files.push(file);
    }
  }
  if (files.length > 0) {
    addPendingImages(files);
  }
});

composerDropzone.addEventListener("dragover", (event) => {
  event.preventDefault();
  composerDropzone.classList.add("drag-over");
});

composerDropzone.addEventListener("dragleave", () => {
  composerDropzone.classList.remove("drag-over");
});

composerDropzone.addEventListener("drop", (event) => {
  event.preventDefault();
  composerDropzone.classList.remove("drag-over");
  if (event.dataTransfer?.files) {
    addPendingImages(event.dataTransfer.files);
  }
});

// --- Search & Filter ---
searchInput.addEventListener("input", () => {
  state.searchQuery = searchInput.value.trim().toLowerCase();
  searchClear.hidden = state.searchQuery.length === 0;
  renderFeed();

  clearTimeout(state.searchDebounceTimer);
  if (state.searchQuery.length >= 2 && state.hasMore && !state.demoMode) {
    state.searchDebounceTimer = setTimeout(() => {
      searchRemainingPages();
    }, 250);
  }
});

searchClear.addEventListener("click", () => {
  searchInput.value = "";
  state.searchQuery = "";
  searchClear.hidden = true;
  renderFeed();
  searchInput.focus();
});

function setSearchOpen(open) {
  searchBar.hidden = !open;
  navHomeBtn.classList.toggle("active", !open);
  navSearchBtn.classList.toggle("active", open);
  if (open) {
    searchInput.focus();
  } else {
    searchInput.value = "";
    state.searchQuery = "";
    searchClear.hidden = true;
    renderFeed();
  }
}

searchDoneBtn.addEventListener("click", () => setSearchOpen(false));

navHomeBtn.addEventListener("click", () => {
  if (!searchBar.hidden) setSearchOpen(false);
  window.scrollTo({ top: 0, behavior: "smooth" });
});

navSearchBtn.addEventListener("click", () => {
  setSearchOpen(searchBar.hidden);
});

navPostBtn.addEventListener("click", () => {
  composeDialog.showModal();
  composerText.focus();
});

topUserBtn.addEventListener("click", () => {
  userDialog.showModal();
});

let prevScrollY = window.scrollY;
let anchorScrollY = window.scrollY;
window.addEventListener(
  "scroll",
  () => {
    if (floatingBar.hidden) return;
    const currentY = Math.max(0, window.scrollY);
    if (currentY < 24) {
      floatingBar.classList.remove("is-hidden");
      topBar.classList.remove("is-hidden");
      prevScrollY = currentY;
      anchorScrollY = currentY;
      return;
    }

    // Ignore bottom rubber-band bounce
    if (currentY + window.innerHeight >= document.documentElement.scrollHeight - 4) {
      prevScrollY = currentY;
      return;
    }

    if (currentY > prevScrollY) {
      if (anchorScrollY > prevScrollY) anchorScrollY = prevScrollY;
      if (currentY - anchorScrollY >= 16) {
        floatingBar.classList.add("is-hidden");
        if (searchBar.hidden) topBar.classList.add("is-hidden");
        anchorScrollY = currentY;
      }
    } else if (currentY < prevScrollY) {
      if (anchorScrollY < prevScrollY) anchorScrollY = prevScrollY;
      if (anchorScrollY - currentY >= 12) {
        floatingBar.classList.remove("is-hidden");
        topBar.classList.remove("is-hidden");
        anchorScrollY = currentY;
      }
    }
    prevScrollY = currentY;
  },
  { passive: true }
);

document.addEventListener("keydown", (event) => {
  if (
    event.key === "/" &&
    !appView.hidden &&
    document.activeElement?.tagName !== "INPUT" &&
    document.activeElement?.tagName !== "TEXTAREA"
  ) {
    event.preventDefault();
    setSearchOpen(true);
  }
});

document.querySelectorAll(".filter-chip[data-filter]").forEach((btn) => {
  btn.addEventListener("click", () => {
    state.filterMode = btn.getAttribute("data-filter");
    state.selectedTag = null;
    updateFilterUI();
    renderFeed();
  });
});

function updateFilterUI() {
  document.querySelectorAll(".filter-chip[data-filter]").forEach((btn) => {
    const mode = btn.getAttribute("data-filter");
    btn.classList.toggle("active", state.selectedTag === null && state.filterMode === mode);
  });
  renderTagFilters();
}

function renderTagFilters() {
  const counts = new Map();
  for (const note of state.notes) {
    for (const tag of note.tags || []) {
      counts.set(tag, (counts.get(tag) || 0) + 1);
    }
  }

  const sorted = Array.from(counts.entries()).sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
  tagFilters.replaceChildren();

  for (const [tag, count] of sorted) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "filter-chip";
    if (state.selectedTag === tag) btn.classList.add("active");
    btn.textContent = `#${tag} (${count})`;
    btn.addEventListener("click", () => {
      state.selectedTag = state.selectedTag === tag ? null : tag;
      updateFilterUI();
      renderFeed();
      if (state.selectedTag) {
        fetchTagNotesFromServer(state.selectedTag);
      }
    });
    tagFilters.appendChild(btn);
  }
}

// --- Rendering Notes (Markdown, Zero innerHTML with user data) ---
function createSafeLink(href, label) {
  const parsed = new URL(href);
  if (parsed.protocol !== "http:" && parsed.protocol !== "https:") {
    return document.createTextNode(label);
  }
  const link = document.createElement("a");
  link.className = "note-link";
  link.href = parsed.href;
  link.target = "_blank";
  link.rel = "noopener noreferrer";
  link.textContent = label;
  return link;
}

function createInlineTagButton(tagToken) {
  const tagName = tagToken.slice(1).toLowerCase();
  const tagBtn = document.createElement("button");
  tagBtn.type = "button";
  tagBtn.className = "inline-tag";
  tagBtn.textContent = tagToken;
  tagBtn.addEventListener("click", () => {
    state.selectedTag = state.selectedTag === tagName ? null : tagName;
    updateFilterUI();
    renderFeed();
    if (state.selectedTag) {
      fetchTagNotesFromServer(state.selectedTag);
    }
  });
  return tagBtn;
}

function appendInlineMarkdown(parent, text, depth = 0) {
  if (!text) return;
  if (depth >= 3) {
    parent.appendChild(document.createTextNode(text));
    return;
  }

  const inlineRegex =
    /(`[^`\n]+`|\[[^\]]+\]\(https?:\/\/[^\s)]+\)|\*\*[^*\n]+?\*\*|__[^_\n]+?__|~~[^~\n]+?~~|(?<!\*)\*(?:[^*\s][^*\n]*?[^*\s]|[^*\s])\*(?!\*)|https?:\/\/[^\s<>"')\]}]+|(?:^|[\s(])#[a-zA-Z0-9_\u00C0-\u024F\u0E00-\u0E7F-]{1,40})/gi;

  let lastIndex = 0;
  let match;

  while ((match = inlineRegex.exec(text)) !== null) {
    const full = match[0];
    const start = match.index;

    if (start > lastIndex) {
      parent.appendChild(document.createTextNode(text.slice(lastIndex, start)));
    }

    if (full.startsWith("`") && full.endsWith("`")) {
      const code = document.createElement("code");
      code.className = "md-inline-code";
      code.textContent = full.slice(1, -1);
      parent.appendChild(code);
    } else if (full.startsWith("[")) {
      const mdLink = full.match(/^\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)$/i);
      if (mdLink) {
        try {
          parent.appendChild(createSafeLink(mdLink[2], mdLink[1]));
        } catch (_) {
          parent.appendChild(document.createTextNode(full));
        }
      } else {
        parent.appendChild(document.createTextNode(full));
      }
    } else if (
      (full.startsWith("**") && full.endsWith("**")) ||
      (full.startsWith("__") && full.endsWith("__"))
    ) {
      const strong = document.createElement("strong");
      appendInlineMarkdown(strong, full.slice(2, -2), depth + 1);
      parent.appendChild(strong);
    } else if (full.startsWith("~~") && full.endsWith("~~")) {
      const del = document.createElement("del");
      appendInlineMarkdown(del, full.slice(2, -2), depth + 1);
      parent.appendChild(del);
    } else if (full.startsWith("*") && full.endsWith("*")) {
      const em = document.createElement("em");
      appendInlineMarkdown(em, full.slice(1, -1), depth + 1);
      parent.appendChild(em);
    } else if (/^https?:\/\//i.test(full)) {
      const cleaned = full.replace(/[.,;:!?]+$/, "");
      const trailing = full.slice(cleaned.length);
      try {
        parent.appendChild(createSafeLink(cleaned, cleaned));
        if (trailing) parent.appendChild(document.createTextNode(trailing));
      } catch (_) {
        parent.appendChild(document.createTextNode(full));
      }
    } else {
      const hashPos = full.indexOf("#");
      if (hashPos > 0) {
        parent.appendChild(document.createTextNode(full.slice(0, hashPos)));
      }
      parent.appendChild(createInlineTagButton(full.slice(hashPos)));
    }

    lastIndex = start + full.length;
  }

  if (lastIndex < text.length) {
    parent.appendChild(document.createTextNode(text.slice(lastIndex)));
  }
}

function renderMarkdown(container, text) {
  const lines = text.replace(/\r\n?/g, "\n").split("\n");
  let i = 0;

  while (i < lines.length) {
    const line = lines[i];

    // Fenced code block
    if (/^```/.test(line.trim())) {
      const codeLines = [];
      i++;
      while (i < lines.length && !/^```/.test(lines[i].trim())) {
        codeLines.push(lines[i]);
        i++;
      }
      if (i < lines.length) i++;
      const pre = document.createElement("pre");
      pre.className = "md-code-block";
      const code = document.createElement("code");
      code.textContent = codeLines.join("\n");
      pre.appendChild(code);
      container.appendChild(pre);
      continue;
    }

    // Blank line
    if (!line.trim()) {
      i++;
      continue;
    }

    // Heading (# .. ### with required space so #hashtag stays a paragraph)
    const headingMatch = line.match(/^(#{1,3})\s+(.+)$/);
    if (headingMatch) {
      const level = headingMatch[1].length;
      const h = document.createElement("div");
      h.className = `md-heading md-h${level}`;
      appendInlineMarkdown(h, headingMatch[2]);
      container.appendChild(h);
      i++;
      continue;
    }

    // Horizontal rule
    if (/^(?:-{3,}|\*{3,}|_{3,})\s*$/.test(line.trim())) {
      const hr = document.createElement("hr");
      hr.className = "md-hr";
      container.appendChild(hr);
      i++;
      continue;
    }

    // Blockquote
    if (/^>\s?/.test(line)) {
      const bq = document.createElement("blockquote");
      bq.className = "md-quote";
      let first = true;
      while (i < lines.length && /^>\s?/.test(lines[i])) {
        if (!first) bq.appendChild(document.createElement("br"));
        first = false;
        appendInlineMarkdown(bq, lines[i].replace(/^>\s?/, ""));
        i++;
      }
      container.appendChild(bq);
      continue;
    }

    // Task list item
    const taskMatch = line.match(/^[-*]\s+\[([ xX])\]\s+(.+)$/);
    if (taskMatch) {
      const isChecked = taskMatch[1].toLowerCase() === "x";
      const row = document.createElement("div");
      row.className = isChecked ? "md-task is-checked" : "md-task";
      const box = document.createElement("span");
      box.className = "md-task-box";
      box.textContent = isChecked ? "✓" : "";
      const label = document.createElement("span");
      label.className = "md-task-text";
      appendInlineMarkdown(label, taskMatch[2]);
      row.append(box, label);
      container.appendChild(row);
      i++;
      continue;
    }

    // Unordered list
    if (/^[-*]\s+/.test(line)) {
      const ul = document.createElement("ul");
      ul.className = "md-list";
      while (
        i < lines.length &&
        /^[-*]\s+/.test(lines[i]) &&
        !/^[-*]\s+\[([ xX])\]\s+/.test(lines[i])
      ) {
        const li = document.createElement("li");
        appendInlineMarkdown(li, lines[i].replace(/^[-*]\s+/, ""));
        ul.appendChild(li);
        i++;
      }
      container.appendChild(ul);
      continue;
    }

    // Ordered list
    if (/^\d+\.\s+/.test(line)) {
      const ol = document.createElement("ol");
      ol.className = "md-list";
      while (i < lines.length && /^\d+\.\s+/.test(lines[i])) {
        const li = document.createElement("li");
        appendInlineMarkdown(li, lines[i].replace(/^\d+\.\s+/, ""));
        ol.appendChild(li);
        i++;
      }
      container.appendChild(ol);
      continue;
    }

    // Paragraph
    const p = document.createElement("p");
    p.className = "md-p";
    let firstLine = true;
    while (
      i < lines.length &&
      lines[i].trim() &&
      !/^```/.test(lines[i].trim()) &&
      !/^(#{1,3})\s+/.test(lines[i]) &&
      !/^(?:-{3,}|\*{3,}|_{3,})\s*$/.test(lines[i].trim()) &&
      !/^>\s?/.test(lines[i]) &&
      !/^[-*]\s+/.test(lines[i]) &&
      !/^\d+\.\s+/.test(lines[i])
    ) {
      if (!firstLine) p.appendChild(document.createElement("br"));
      firstLine = false;
      appendInlineMarkdown(p, lines[i]);
      i++;
    }
    container.appendChild(p);
  }
}

function getFilteredNotes() {
  const pinned = [];
  const unpinned = [];

  for (const note of state.notes) {
    if (state.filterMode === "pinned" && !note.isPinned) continue;
    if (state.selectedTag && !(note.tags || []).includes(state.selectedTag)) continue;

    if (state.searchQuery) {
      const haystack = [
        note.text || "",
        note.linkTitle || "",
        ...(note.urls || []),
        ...(note.tags || []).map((t) => `#${t}`)
      ]
        .join(" ")
        .toLowerCase();
      if (!haystack.includes(state.searchQuery)) continue;
    }

    if (note.isPinned) {
      pinned.push(note);
    } else {
      unpinned.push(note);
    }
  }

  pinned.sort((a, b) => (b.createdAt?.getTime?.() || 0) - (a.createdAt?.getTime?.() || 0));
  unpinned.sort((a, b) => (b.createdAt?.getTime?.() || 0) - (a.createdAt?.getTime?.() || 0));
  return [...pinned, ...unpinned];
}

function renderFeed() {
  feedLoading.hidden = true;
  const visible = getFilteredNotes();
  notesFeed.replaceChildren();

  if (visible.length === 0) {
    const empty = document.createElement("div");
    empty.className = "empty-state";
    const h3 = document.createElement("h3");
    const p = document.createElement("p");

    if (state.isSearchingAll) {
      h3.textContent = "Searching older notes...";
      p.textContent = "Scanning your note history for matches.";
    } else if (state.notes.length === 0) {
      h3.textContent = "No notes yet";
      p.textContent = "Write a quick note, paste a URL, or drop a screenshot above.";
    } else {
      h3.textContent = "No matching notes";
      p.textContent = "Try clearing your search or hashtag filter.";
    }

    empty.append(h3, p);
    notesFeed.appendChild(empty);
    updateFeedFooter();
    return;
  }

  for (const note of visible) {
    notesFeed.appendChild(buildNoteCard(note));
  }

  updateFeedFooter();
}

function updateFeedFooter() {
  if (state.notes.length === 0) {
    feedFooter.hidden = true;
    return;
  }

  const isFiltering =
    state.filterMode === "pinned" || state.selectedTag !== null || state.searchQuery.length > 0;

  feedFooter.hidden = !state.hasMore && !state.isLoadingMore && !state.isSearchingAll && state.notes.length <= PAGE_SIZE;

  if (state.isSearchingAll) {
    loadMoreBtn.hidden = true;
    feedFooterStatus.textContent = "Searching older notes...";
  } else if (state.isLoadingMore) {
    loadMoreBtn.hidden = true;
    feedFooterStatus.textContent = "Loading more...";
  } else if (state.hasMore) {
    loadMoreBtn.hidden = false;
    loadMoreBtn.textContent = isFiltering ? "Load more older notes" : "Load more notes";
    feedFooterStatus.textContent = "";
  } else if (state.notes.length > PAGE_SIZE) {
    loadMoreBtn.hidden = true;
    feedFooterStatus.textContent = "All notes loaded";
  } else {
    loadMoreBtn.hidden = true;
    feedFooterStatus.textContent = "";
  }
}

function buildNoteCard(note) {
  const article = document.createElement("article");
  article.className = "note-card";

  // Header
  const header = document.createElement("div");
  header.className = "note-header";

  const meta = document.createElement("div");
  meta.className = "note-meta";

  if (note.isPinned) {
    const pinBadge = document.createElement("span");
    pinBadge.className = "pin-badge";
    pinBadge.textContent = "★ Pinned";
    meta.appendChild(pinBadge);
  }

  const timeEl = document.createElement("time");
  const created = note.createdAt instanceof Date ? note.createdAt : new Date();
  timeEl.dateTime = created.toISOString();
  timeEl.title = created.toLocaleString();
  timeEl.textContent = formatRelativeTime(created);
  meta.appendChild(timeEl);

  if (note.source && note.source !== "web") {
    const sourceEl = document.createElement("span");
    sourceEl.className = "source-badge";
    sourceEl.textContent = note.source === "ios-share" ? "iOS Share" : "iOS";
    meta.appendChild(sourceEl);
  }

  const actions = document.createElement("div");
  actions.className = "note-actions";

  const pinBtn = document.createElement("button");
  pinBtn.type = "button";
  pinBtn.className = "icon-btn small";
  pinBtn.title = note.isPinned ? "Unpin note" : "Pin note";
  pinBtn.setAttribute("aria-label", pinBtn.title);
  pinBtn.textContent = note.isPinned ? "★" : "☆";
  pinBtn.addEventListener("click", () => handleTogglePin(note));

  const copyBtn = document.createElement("button");
  copyBtn.type = "button";
  copyBtn.className = "icon-btn small";
  copyBtn.title = "Copy note";
  copyBtn.setAttribute("aria-label", "Copy note");
  copyBtn.textContent = "⧉";
  copyBtn.addEventListener("click", async () => {
    try {
      await navigator.clipboard.writeText(note.text || "");
      showToast("Copied to clipboard");
    } catch (_) {
      showToast("Could not copy");
    }
  });

  const editBtn = document.createElement("button");
  editBtn.type = "button";
  editBtn.className = "icon-btn small";
  editBtn.title = "Edit note";
  editBtn.setAttribute("aria-label", "Edit note");
  editBtn.textContent = "✎";
  editBtn.addEventListener("click", () => {
    state.editingNoteId = note.id;
    editTextarea.value = note.text || "";
    editDialog.showModal();
  });

  const deleteBtn = document.createElement("button");
  deleteBtn.type = "button";
  deleteBtn.className = "icon-btn small";
  deleteBtn.title = "Delete note";
  deleteBtn.setAttribute("aria-label", "Delete note");
  deleteBtn.textContent = "🗑";
  deleteBtn.addEventListener("click", () => {
    state.deletingNoteId = note.id;
    deleteDialog.showModal();
  });

  actions.append(pinBtn, copyBtn, editBtn, deleteBtn);
  header.append(meta, actions);
  article.appendChild(header);

  // Body text
  if (note.text) {
    const body = document.createElement("div");
    body.className = "note-text";
    renderMarkdown(body, note.text);
    article.appendChild(body);
  }

  // Optional link title card (captured from iOS Share Extension)
  if (note.linkTitle && Array.isArray(note.urls) && note.urls.length > 0) {
    try {
      const parsed = new URL(note.urls[0]);
      const card = document.createElement("div");
      card.className = "note-link-title";
      const link = document.createElement("a");
      link.href = parsed.href;
      link.target = "_blank";
      link.rel = "noopener noreferrer";
      link.textContent = note.linkTitle;
      const domain = document.createElement("div");
      domain.className = "note-link-domain";
      domain.textContent = parsed.hostname;
      card.append(link, domain);
      article.appendChild(card);
    } catch (_) {}
  }

  // Images
  const images = note.imageUrls || [];
  if (images.length > 0) {
    const grid = document.createElement("div");
    grid.className = `note-images count-${Math.min(images.length, 4)}`;

    for (const url of images) {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "note-image-btn";
      btn.setAttribute("aria-label", "View image");

      const img = document.createElement("img");
      img.src = url;
      img.alt = "Note attachment";
      img.loading = "lazy";

      btn.addEventListener("click", () => {
        lightboxImg.src = url;
        lightboxOpenLink.href = url;
        if (url.startsWith("data:")) {
          lightboxOpenLink.removeAttribute("target");
          lightboxOpenLink.download = "pnrynote-image.jpg";
          lightboxOpenLink.textContent = "Download";
        } else {
          lightboxOpenLink.removeAttribute("download");
          lightboxOpenLink.target = "_blank";
          lightboxOpenLink.textContent = "Open original";
        }
        lightboxDialog.showModal();
      });

      btn.appendChild(img);
      grid.appendChild(btn);
    }
    article.appendChild(grid);
  }

  return article;
}

// --- CRUD Operations ---
composerForm.addEventListener("submit", async (event) => {
  event.preventDefault();
  const text = composerText.value.trim();
  if (!text && state.pendingImages.length === 0) return;
  if (state.isPosting) return;

  state.isPosting = true;
  postBtn.disabled = true;
  postBtn.textContent = "Posting...";

  try {
    const urls = extractURLs(text);
    const tags = extractTags(text);

    const imageUrls = await Promise.all(
      state.pendingImages.map((item) => compressImageToDataURL(item.file))
    );

    if (state.demoMode) {
      const demoNote = {
        id: crypto.randomUUID(),
        text,
        urls,
        linkTitle: null,
        tags,
        imageUrls,
        isPinned: false,
        createdAt: new Date(),
        updatedAt: new Date(),
        source: "web"
      };
      state.notes.unshift(demoNote);
      saveDemoNotes();
      updateFilterUI();
      renderFeed();
    } else if (state.user) {
      if (state.hasLoadedOlderPages && state.liveNotes.length >= PAGE_SIZE) {
        const tailNote = state.liveNotes[PAGE_SIZE - 1];
        if (!state.olderNotes.some((n) => n.id === tailNote.id)) {
          state.olderNotes.unshift(tailNote);
        }
      }
      const notesCol = collection(db, "users", state.user.uid, "notes");
      const noteRef = doc(notesCol);

      await setDoc(noteRef, {
        text,
        urls,
        linkTitle: null,
        tags,
        imageUrls,
        isPinned: false,
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
        source: "web"
      });
    }

    composerText.value = "";
    clearPendingImages();
    updateComposerHint();
    if (composeDialog.open) composeDialog.close();
  } catch (err) {
    console.error(err);
    showToast("Failed to post note");
  } finally {
    state.isPosting = false;
    postBtn.textContent = "Post";
    updateComposerHint();
  }
});

editForm.addEventListener("submit", async (event) => {
  event.preventDefault();
  const noteId = state.editingNoteId;
  const newText = editTextarea.value.trim();
  if (!noteId || !newText) return;

  const urls = extractURLs(newText);
  const tags = extractTags(newText);

  try {
    if (state.demoMode) {
      const target = state.notes.find((n) => n.id === noteId);
      if (target) {
        target.text = newText;
        target.urls = urls;
        target.tags = tags;
        target.updatedAt = new Date();
        saveDemoNotes();
        updateFilterUI();
        renderFeed();
      }
    } else if (state.user) {
      await updateDoc(doc(db, "users", state.user.uid, "notes", noteId), {
        text: newText,
        urls,
        tags,
        updatedAt: serverTimestamp()
      });
      for (const list of [state.olderNotes, state.tagMatchedNotes]) {
        const target = list.find((n) => n.id === noteId);
        if (target) {
          target.text = newText;
          target.urls = urls;
          target.tags = tags;
          target.updatedAt = new Date();
        }
      }
      rebuildMergedNotes();
      updateFilterUI();
      renderFeed();
    }
    editDialog.close();
    showToast("Note updated");
  } catch (err) {
    console.error(err);
    showToast("Failed to update note");
  }
});

async function handleTogglePin(note) {
  try {
    if (state.demoMode) {
      note.isPinned = !note.isPinned;
      saveDemoNotes();
      renderFeed();
    } else if (state.user) {
      const nextPinned = !note.isPinned;
      await updateDoc(doc(db, "users", state.user.uid, "notes", note.id), {
        isPinned: nextPinned,
        updatedAt: serverTimestamp()
      });
      for (const list of [state.olderNotes, state.tagMatchedNotes]) {
        const target = list.find((n) => n.id === note.id);
        if (target) {
          target.isPinned = nextPinned;
        }
      }
      rebuildMergedNotes();
      renderFeed();
    }
  } catch (err) {
    console.error(err);
    showToast("Failed to update pin");
  }
}

confirmDeleteBtn.addEventListener("click", async () => {
  const noteId = state.deletingNoteId;
  if (!noteId) return;

  try {
    if (state.demoMode) {
      state.notes = state.notes.filter((n) => n.id !== noteId);
      saveDemoNotes();
      updateFilterUI();
      renderFeed();
    } else if (state.user) {
      await deleteDoc(doc(db, "users", state.user.uid, "notes", noteId));
      const beforeLen = state.olderNotes.length + state.tagMatchedNotes.length;
      state.olderNotes = state.olderNotes.filter((n) => n.id !== noteId);
      state.tagMatchedNotes = state.tagMatchedNotes.filter((n) => n.id !== noteId);
      if (state.olderNotes.length + state.tagMatchedNotes.length !== beforeLen) {
        rebuildMergedNotes();
        updateFilterUI();
        renderFeed();
      }
    }
    deleteDialog.close();
    showToast("Note deleted");
  } catch (err) {
    console.error(err);
    showToast("Failed to delete note");
  }
});

// --- Demo Mode ---
function loadDemoNotes() {
  try {
    const raw = localStorage.getItem(DEMO_STORAGE_KEY);
    if (raw) {
      const parsed = JSON.parse(raw);
      return parsed.map((n) => ({
        ...n,
        createdAt: new Date(n.createdAt),
        updatedAt: new Date(n.updatedAt)
      }));
    }
  } catch (_) {}
  return [
    {
      id: "demo-1",
      text: "Welcome to pnryNote! Paste any URL like https://firebase.google.com or add #ideas #reading to organize your thoughts.",
      urls: ["https://firebase.google.com"],
      linkTitle: "Firebase | Google's Mobile and Web App Development Platform",
      tags: ["ideas", "reading"],
      imageUrls: [],
      imagePaths: [],
      isPinned: true,
      createdAt: new Date(),
      updatedAt: new Date(),
      source: "web"
    }
  ];
}

function saveDemoNotes() {
  try {
    localStorage.setItem(DEMO_STORAGE_KEY, JSON.stringify(state.notes));
  } catch (_) {}
}

function enterDemoMode() {
  state.demoMode = true;
  state.notes = loadDemoNotes();
  topBar.hidden = false;
  topBar.classList.remove("is-hidden");
  themeToggle.hidden = true;
  topUserBtn.hidden = false;
  topUserAvatar.hidden = true;
  topUserIcon.hidden = false;
  authView.hidden = true;
  appView.hidden = false;
  floatingBar.hidden = false;
  floatingBar.classList.remove("is-hidden");
  demoBanner.hidden = false;
  userDialogName.textContent = "Demo Mode";
  userDialogEmail.textContent = "Local browser storage only";
  userDialogAvatar.hidden = true;
  updateFilterUI();
  renderFeed();
  updateComposerHint();
}

function exitDemoMode() {
  state.demoMode = false;
  state.notes = [];
  demoBanner.hidden = true;
  topBar.hidden = false;
  topBar.classList.remove("is-hidden");
  themeToggle.hidden = false;
  topUserBtn.hidden = true;
  appView.hidden = true;
  floatingBar.hidden = true;
  setSearchOpen(false);
  authView.hidden = false;
}

demoModeBtn.addEventListener("click", enterDemoMode);
exitDemoBtn.addEventListener("click", exitDemoMode);

function mapNoteDoc(docSnap) {
  const data = docSnap.data();
  return {
    id: docSnap.id,
    ...data,
    createdAt: data.createdAt?.toDate ? data.createdAt.toDate() : new Date(),
    updatedAt: data.updatedAt?.toDate ? data.updatedAt.toDate() : new Date()
  };
}

function rebuildMergedNotes() {
  const seen = new Set();
  const merged = [];

  const sortedPinned = [...state.pinnedNotes].sort(
    (a, b) => (b.createdAt?.getTime?.() || 0) - (a.createdAt?.getTime?.() || 0)
  );

  for (const n of sortedPinned) {
    if (!seen.has(n.id)) {
      seen.add(n.id);
      merged.push(n);
    }
  }
  for (const n of state.liveNotes) {
    if (!seen.has(n.id)) {
      seen.add(n.id);
      merged.push(n);
    }
  }
  for (const n of state.olderNotes) {
    if (!seen.has(n.id)) {
      seen.add(n.id);
      merged.push(n);
    }
  }
  for (const n of state.tagMatchedNotes) {
    if (!seen.has(n.id)) {
      seen.add(n.id);
      merged.push(n);
    }
  }
  state.notes = merged;
}

async function fetchNextPage(batchSize = PAGE_SIZE) {
  if (!state.user || !state.lastCursorDoc || !state.hasMore || state.isLoadingMore) return 0;

  state.isLoadingMore = true;
  updateFeedFooter();

  try {
    const q = query(
      collection(db, "users", state.user.uid, "notes"),
      orderBy("createdAt", "desc"),
      startAfter(state.lastCursorDoc),
      limit(batchSize + 1)
    );
    const snap = await getDocs(q);
    const pageDocs = snap.docs.slice(0, batchSize);
    const existingIds = new Set(state.olderNotes.map((n) => n.id));

    for (const d of pageDocs) {
      if (!existingIds.has(d.id)) {
        state.olderNotes.push(mapNoteDoc(d));
      }
    }

    if (pageDocs.length > 0) {
      state.lastCursorDoc = pageDocs[pageDocs.length - 1];
    }
    state.hasMore = snap.docs.length > batchSize;
    state.hasLoadedOlderPages = true;
    rebuildMergedNotes();
    updateFilterUI();
    renderFeed();
    return pageDocs.length;
  } catch (err) {
    console.error(err);
    showToast("Failed to load more notes");
    return -1;
  } finally {
    state.isLoadingMore = false;
    updateFeedFooter();
  }
}

async function loadMoreNotes() {
  if (!state.hasMore || state.isLoadingMore) return;

  if (state.demoMode) {
    state.demoVisibleCount += PAGE_SIZE;
    state.hasMore = false;
    renderFeed();
    return;
  }

  await fetchNextPage(PAGE_SIZE);
}

async function searchRemainingPages() {
  if (state.demoMode || !state.user || !state.hasMore || state.isSearchingAll || state.searchQuery.length < 2) {
    return;
  }
  state.isSearchingAll = true;
  renderFeed();
  updateFeedFooter();

  try {
    while (state.hasMore && state.searchQuery.length >= 2 && state.user && state.lastCursorDoc) {
      const loaded = await fetchNextPage(SEARCH_BATCH_SIZE);
      if (loaded <= 0) break;
    }
  } finally {
    state.isSearchingAll = false;
    renderFeed();
    updateFeedFooter();
  }
}

async function fetchTagNotesFromServer(tag) {
  if (state.demoMode || !state.user || !state.hasMore || state.fetchedTags.has(tag)) return;
  state.fetchedTags.add(tag);

  try {
    const q = query(
      collection(db, "users", state.user.uid, "notes"),
      where("tags", "array-contains", tag)
    );
    const snap = await getDocs(q);
    const existingIds = new Set(state.tagMatchedNotes.map((n) => n.id));
    for (const d of snap.docs) {
      if (!existingIds.has(d.id)) {
        state.tagMatchedNotes.push(mapNoteDoc(d));
      }
    }
    rebuildMergedNotes();
    updateFilterUI();
    renderFeed();
  } catch (err) {
    console.error(err);
  }
}

loadMoreBtn.addEventListener("click", loadMoreNotes);

const feedObserver = new IntersectionObserver(
  (entries) => {
    if (entries.some((e) => e.isIntersecting) && !appView.hidden && state.hasMore && !state.isLoadingMore) {
      loadMoreNotes();
    }
  },
  { rootMargin: "300px" }
);
feedObserver.observe(feedSentinel);

// --- Firebase Initialization & Auth ---
function showSignedInUI(user) {
  state.user = user;
  state.pinnedNotes = [];
  state.liveNotes = [];
  state.olderNotes = [];
  state.tagMatchedNotes = [];
  state.fetchedTags = new Set();
  state.lastCursorDoc = null;
  state.hasMore = false;
  state.isLoadingMore = false;
  state.isSearchingAll = false;
  state.hasLoadedOlderPages = false;

  topBar.hidden = false;
  topBar.classList.remove("is-hidden");
  themeToggle.hidden = true;
  topUserBtn.hidden = false;
  authView.hidden = true;
  appView.hidden = false;
  floatingBar.hidden = false;
  floatingBar.classList.remove("is-hidden");
  demoBanner.hidden = true;

  userDialogName.textContent = user.displayName || "Signed in";
  userDialogEmail.textContent = user.email || "";
  if (user.photoURL) {
    topUserAvatar.src = user.photoURL;
    topUserAvatar.hidden = false;
    topUserIcon.hidden = true;
    userDialogAvatar.src = user.photoURL;
    userDialogAvatar.hidden = false;
    composerAvatar.src = user.photoURL;
    composerAvatar.hidden = false;
  } else {
    topUserAvatar.hidden = true;
    topUserIcon.hidden = false;
    userDialogAvatar.hidden = true;
    composerAvatar.hidden = true;
  }

  feedLoading.hidden = false;
  const notesCol = collection(db, "users", user.uid, "notes");

  const pinnedQuery = query(notesCol, where("isPinned", "==", true));
  state.unsubscribePinned = onSnapshot(
    pinnedQuery,
    (snapshot) => {
      state.pinnedNotes = snapshot.docs.map(mapNoteDoc);
      rebuildMergedNotes();
      updateFilterUI();
      renderFeed();
    },
    (err) => {
      console.error(err);
    }
  );

  const recentQuery = query(notesCol, orderBy("createdAt", "desc"), limit(PAGE_SIZE + 1));
  state.unsubscribeNotes = onSnapshot(
    recentQuery,
    (snapshot) => {
      const pageDocs = snapshot.docs.slice(0, PAGE_SIZE);
      state.liveNotes = pageDocs.map(mapNoteDoc);
      if (!state.hasLoadedOlderPages) {
        state.hasMore = snapshot.docs.length > PAGE_SIZE;
        state.lastCursorDoc = pageDocs.length > 0 ? pageDocs[pageDocs.length - 1] : null;
      }
      rebuildMergedNotes();
      updateFilterUI();
      renderFeed();
    },
    (err) => {
      console.error(err);
      feedLoading.hidden = true;
      showToast("Error syncing notes");
    }
  );
  updateComposerHint();
}

function showSignedOutUI() {
  if (state.unsubscribePinned) {
    state.unsubscribePinned();
    state.unsubscribePinned = null;
  }
  if (state.unsubscribeNotes) {
    state.unsubscribeNotes();
    state.unsubscribeNotes = null;
  }
  state.user = null;
  state.notes = [];
  state.pinnedNotes = [];
  state.liveNotes = [];
  state.olderNotes = [];
  state.tagMatchedNotes = [];
  state.fetchedTags = new Set();
  state.lastCursorDoc = null;
  state.hasMore = false;
  state.isSearchingAll = false;
  state.hasLoadedOlderPages = false;
  topBar.hidden = false;
  topBar.classList.remove("is-hidden");
  themeToggle.hidden = false;
  topUserBtn.hidden = true;
  authView.hidden = false;
  appView.hidden = true;
  floatingBar.hidden = true;
  searchBar.hidden = true;
}

if (!state.configured) {
  configWarning.hidden = false;
  googleSignInBtn.disabled = true;
  googleSignInBtn.title = "Configure web/firebase-config.js first";
  showSignedOutUI();
} else {
  const app = initializeApp(firebaseConfig);
  auth = getAuth(app);

  try {
    db = initializeFirestore(app, {
      localCache: persistentLocalCache({ tabManager: persistentMultipleTabManager() })
    });
  } catch (_) {
    db = getFirestore(app);
  }

  const provider = new GoogleAuthProvider();
  googleSignInBtn.addEventListener("click", async () => {
    authError.hidden = true;
    try {
      await signInWithPopup(auth, provider);
    } catch (err) {
      if (err?.code === "auth/popup-blocked") {
        await signInWithRedirect(auth, provider);
      } else {
        authError.textContent = err?.message || "Sign-in failed";
        authError.hidden = false;
      }
    }
  });

  userSignOutBtn.addEventListener("click", () => {
    userDialog.close();
    if (state.demoMode) {
      exitDemoMode();
    } else {
      signOut(auth);
    }
  });

  onAuthStateChanged(auth, (user) => {
    if (user) {
      showSignedInUI(user);
    } else {
      showSignedOutUI();
    }
  });
}
