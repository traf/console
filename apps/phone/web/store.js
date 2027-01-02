// What the phone remembers: its link to the Mac, in the browser's own database, where the secret can be used but not
// read. How the panel looked last goes in plain storage, so it's there before anything else is.

const DATABASE = "console", STORE = "link", KEY = "mac";

const request = (work) =>
  new Promise((resolve, reject) => {
    work.onsuccess = () => resolve(work.result);
    work.onerror = () => reject(work.error);
  });

async function store(mode, work) {
  const opening = indexedDB.open(DATABASE, 1);
  opening.onupgradeneeded = () => opening.result.createObjectStore(STORE);
  const database = await request(opening);
  try {
    const transaction = database.transaction(STORE, mode);
    const result = await request(work(transaction.objectStore(STORE)));
    if (mode === "readwrite") {
      await new Promise((resolve, reject) => {
        transaction.oncomplete = resolve;
        transaction.onabort = transaction.onerror = () => reject(transaction.error);
      });
    }
    return result;
  } finally {
    database.close();
  }
}

export const link = {
  async load() {
    const saved = await store("readonly", (links) => links.get(KEY)).catch(() => null);
    return saved?.room && saved.secret instanceof CryptoKey ? saved : null;
  },
  async save(link) {
    await store("readwrite", (links) => links.put(link, KEY));
    // So the browser doesn't clear it to make room.
    navigator.storage?.persist?.().catch(() => {});
  },
  forget: () => store("readwrite", (links) => links.delete(KEY)),
};

export const memory = {
  get(name) {
    try {
      return JSON.parse(localStorage.getItem(name));
    } catch {
      return null;
    }
  },
  set(name, value) {
    try {
      if (value === null) localStorage.removeItem(name);
      else localStorage.setItem(name, JSON.stringify(value));
    } catch {
      // Full, or turned off. It's only for looks.
    }
  },
};
