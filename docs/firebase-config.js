export const firebaseConfig = {
  apiKey: "AIzaSyD9vjePJSSQEr28ibgofAyv5pe8XbS-xzA",
  authDomain: "pnrynote.firebaseapp.com",
  projectId: "pnrynote",
  storageBucket: "pnrynote.firebasestorage.app",
  messagingSenderId: "211522145906",
  appId: "1:211522145906:web:e7f011c173c3a2bcbe7ceb"
};

export function isFirebaseConfigured(config) {
  if (!config || typeof config !== "object") return false;
  const required = ["apiKey", "authDomain", "projectId", "appId"];
  return required.every((key) => {
    const val = config[key];
    return typeof val === "string" && val.trim().length > 0 && !val.includes("REPLACE_WITH");
  });
}
