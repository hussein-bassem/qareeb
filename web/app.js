
import { initializeApp } from "https://www.gstatic.com/firebasejs/10.12.2/firebase-app.js";

import {
  getAuth,
  createUserWithEmailAndPassword,
  signInWithEmailAndPassword,
  GoogleAuthProvider,
  signInWithPopup,
  onAuthStateChanged,
  signOut,
  updateProfile
} from "https://www.gstatic.com/firebasejs/10.12.2/firebase-auth.js";

import {
  getFirestore,
  doc,
  getDoc,
  setDoc,
  updateDoc,
  collection,
  query,
  where,
  orderBy,
  limit,
  onSnapshot,
  getDocs,
  addDoc,
  deleteDoc,
  arrayUnion,
  writeBatch,
  serverTimestamp,
  runTransaction
} from "https://www.gstatic.com/firebasejs/10.12.2/firebase-firestore.js";

/* Firebase configuration */

const firebaseConfig = {
  apiKey: "AIzaSyAnSs7tklBypIEcneX1DZlxDfh-WjupwbU",
  authDomain: "qareeb-10b7a.firebaseapp.com",
  projectId: "qareeb-10b7a",
  storageBucket: "qareeb-10b7a.firebasestorage.app",
  messagingSenderId: "788075319490",
  appId: "1:788075319490:web:76c02f4060bcb6c36cab5b",
  measurementId: "G-LR9VCQD5PP"
};

const app = initializeApp(firebaseConfig);
const auth = getAuth(app);
const db = getFirestore(app);

/* State */

let currentUser = null;
let currentProfile = null;
let activeConversation = null;
let activeContact = null;
let activeGroup = null;
let unsubscribeGroups = null;
let unsubscribeChats = null;
let unsubscribeMessages = null;
let isSignup = false;
let chatFilter = "all";
let allChats = [];
let replyTarget = null;
let messageCache = [];
let chatSearchTerm = "";
let typingTimer = null;
let unsubscribeTyping = null;
let typingWriteTimer = null;
let notificationsEnabled = localStorage.getItem("qareeb_notifications") === "true";
let notificationRegistration = null;
const notificationWatchers = new Map();

let favorites = new Set(
  JSON.parse(localStorage.getItem("qareeb_favorites") || "[]")
);

let archived = new Set(
  JSON.parse(localStorage.getItem("qareeb_archived") || "[]")
);

let muted = new Set(
  JSON.parse(localStorage.getItem("qareeb_muted") || "[]")
);

let pinnedMessages = JSON.parse(
  localStorage.getItem("qareeb_pinned_messages") || "{}"
);

let chatBackgrounds = JSON.parse(
  localStorage.getItem("qareeb_chat_backgrounds") || "{}"
);

const CHAT_BACKGROUNDS = [
  { name: "ليلي", value: "linear-gradient(160deg,#171020,#251a35)" },
  { name: "بنفسجي", value: "linear-gradient(160deg,#24143d,#39215b)" },
  { name: "وردي", value: "linear-gradient(160deg,#35172f,#51213f)" },
  { name: "أزرق", value: "linear-gradient(160deg,#142438,#1d3852)" },
  { name: "داكن", value: "linear-gradient(160deg,#151515,#242424)" }
];

/* Helpers */

const $ = id => document.getElementById(id);

function toast(message) {
  const el = $("toast");
  if (!el) return;

  el.textContent = message;
  el.classList.add("show");

  clearTimeout(toast.timer);
  toast.timer = setTimeout(() => {
    el.classList.remove("show");
  }, 3000);
}

function showError(message) {
  $("authError").textContent = message;
}

function normalizeUsername(value) {
  return value.trim().replace(/^@/, "").toLowerCase();
}

function validUsername(value) {
  return value.length >= 4 &&
    /^[a-zA-Z0-9](?:[a-zA-Z0-9._]*[a-zA-Z0-9])$/.test(value);
}

function safeText(value) {
  return String(value ?? "");
}

function saveLocalSets() {
  localStorage.setItem(
    "qareeb_favorites",
    JSON.stringify([...favorites])
  );

  localStorage.setItem(
    "qareeb_archived",
    JSON.stringify([...archived])
  );
  localStorage.setItem("qareeb_muted", JSON.stringify([...muted]));
  localStorage.setItem("qareeb_pinned_messages", JSON.stringify(pinnedMessages));
  localStorage.setItem("qareeb_chat_backgrounds", JSON.stringify(chatBackgrounds));
}

function activeChatKey() {
  if (activeGroup?.id) return `group:${activeGroup.id}`;
  return activeConversation || null;
}

function refreshChatTools() {
  const key = activeChatKey();
  const toolbar = $("chatTools");
  if (!toolbar) return;
  toolbar.classList.toggle("hidden", !key || !activeConversation);
  if (!key || !activeConversation) return;
  $("favoriteChatButton").textContent = favorites.has(key) ? "★ بالمفضلة" : "☆ المفضلة";
  $("archiveChatButton").textContent = archived.has(key) ? "إلغاء الأرشفة" : "أرشفة";
  $("muteChatButton").textContent = muted.has(key) ? "إلغاء الكتم" : "كتم";
}

function applyChatBackground() {
  const messages = $("messages");
  if (!messages) return;
  const key = activeChatKey();
  messages.style.background = key && chatBackgrounds[key]
    ? chatBackgrounds[key]
    : "transparent";
  messages.style.borderRadius = "14px";
  messages.style.transition = "background .2s ease";
}

function renderPinnedBanner() {
  const banner = $("pinnedMessageBanner");
  if (!banner) return;
  const key = activeChatKey();
  const pinnedId = key ? pinnedMessages[key] : null;
  const message = pinnedId ? messageCache.find(item => item.id === pinnedId) : null;
  banner.replaceChildren();
  if (!message) { banner.classList.add("hidden"); return; }
  const jump = document.createElement("button");
  jump.type = "button";
  jump.textContent = `📌 مثبتة: ${safeText(message.text).slice(0, 110)}`;
  jump.style.cssText = "width:100%;text-align:right;padding:10px 13px;border:0;border-radius:12px;background:#35234d;color:#fff;margin:7px 0;cursor:pointer";
  jump.addEventListener("click", () => {
    const target = document.getElementById(`message-${message.id}`);
    target?.scrollIntoView({ behavior: "smooth", block: "center" });
  });
  banner.append(jump);
  banner.classList.remove("hidden");
}

function toggleFavoriteById(id) {
  if (favorites.has(id)) favorites.delete(id); else favorites.add(id);
  saveLocalSets(); refreshChatTools(); renderChats();
}

function toggleArchiveById(id) {
  if (archived.has(id)) archived.delete(id); else archived.add(id);
  saveLocalSets(); refreshChatTools(); renderChats();
}

function toggleMuteById(id) {
  if (muted.has(id)) { muted.delete(id); toast("تم إلغاء كتم المحادثة."); }
  else { muted.add(id); toast("تم كتم المحادثة."); }
  saveLocalSets(); refreshChatTools(); renderChats();
}

function changeChatBackground() {
  if (!activeConversation) return;
  const choices = CHAT_BACKGROUNDS.map((item, index) => `${index + 1}. ${item.name}`).join("\n");
  const answer = prompt(`اختر خلفية المحادثة برقم من 1 إلى ${CHAT_BACKGROUNDS.length}:\n${choices}\n0. الافتراضية`);
  if (answer === null) return;
  const choice = Number(answer);
  const key = activeChatKey();
  if (choice === 0) delete chatBackgrounds[key];
  else if (Number.isInteger(choice) && choice >= 1 && choice <= CHAT_BACKGROUNDS.length) chatBackgrounds[key] = CHAT_BACKGROUNDS[choice - 1].value;
  else return toast("اختيار الخلفية غير صحيح.");
  saveLocalSets(); applyChatBackground();
  toast("تم تحديث خلفية المحادثة.");
}

function pinMessage(message) {
  const key = activeChatKey();
  if (!key) return;
  if (pinnedMessages[key] === message.id) {
    delete pinnedMessages[key];
    toast("تم إلغاء تثبيت الرسالة.");
  } else {
    pinnedMessages[key] = message.id;
    toast("تم تثبيت الرسالة أعلى المحادثة.");
  }
  saveLocalSets(); renderPinnedBanner(); renderMessages();
}

function show(element) {
  element?.classList.remove("hidden");
}

function hide(element) {
  element?.classList.add("hidden");
}

function formatTime(timestamp) {
  if (!timestamp?.toDate) return "";

  return timestamp.toDate().toLocaleTimeString("ar-IQ", {
    hour: "2-digit",
    minute: "2-digit"
  });
}

function conversationId(otherUid) {
  const ids = [currentUser.uid, otherUid].sort();
  const raw = `${ids[0]}|${ids[1]}`;

  return btoa(raw)
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");
}

/* Authentication tabs */

function setAuthMode(signup) {
  isSignup = signup;

  $("loginTab").classList.toggle("active", !signup);
  $("signupTab").classList.toggle("active", signup);

  signup ? show($("nameField")) : hide($("nameField"));
  signup ? show($("usernameField")) : hide($("usernameField"));

  $("authSubmit").textContent = signup
    ? "إنشاء الحساب"
    : "تسجيل الدخول";

  $("password").autocomplete = signup
    ? "new-password"
    : "current-password";

  showError("");
}

$("loginTab").addEventListener("click", () => setAuthMode(false));
$("signupTab").addEventListener("click", () => setAuthMode(true));

/* Sign up and login */

$("authForm").addEventListener("submit", async event => {
  event.preventDefault();

  const email = $("email").value.trim();
  const password = $("password").value;
  const name = $("displayName").value.trim();
  const username = normalizeUsername($("username").value);

  showError("");

  if (!email || password.length < 6) {
    showError("تأكد من البريد وكلمة المرور، ويجب أن تكون 6 أحرف على الأقل.");
    return;
  }

  if (isSignup) {
    if (!name) {
      showError("اكتب الاسم الظاهر.");
      return;
    }

    if (!validUsername(username)) {
      showError("اسم المستخدم يجب أن يكون 4 أحرف على الأقل، ويبدأ وينتهي بحرف أو رقم.");
      return;
    }
  }

  const button = $("authSubmit");
  button.disabled = true;
  button.textContent = "يرجى الانتظار...";

  try {
    if (isSignup) {
      const credential = await createUserWithEmailAndPassword(
        auth,
        email,
        password
      );

      const user = credential.user;

      try {
        const usernameRef = doc(db, "usernames", username);

        await runTransaction(db, async transaction => {
          const existing = await transaction.get(usernameRef);

          if (existing.exists() &&
              existing.data().uid !== user.uid) {
            throw new Error("USERNAME_TAKEN");
          }

          transaction.set(usernameRef, {
            uid: user.uid,
            username,
            displayName: name,
            createdAt: serverTimestamp(),
            updatedAt: serverTimestamp()
          });
        });

        await updateProfile(user, {
          displayName: name
        });

        await setDoc(doc(db, "users", user.uid), {
          displayName: name,
          username,
          privacy: {
            hideLastSeen: false
          },
          createdAt: serverTimestamp()
        }, { merge: true });

      } catch (error) {
        await user.delete().catch(() => {});
        throw error;
      }

      toast("تم إنشاء حسابك بنجاح.");
    } else {
      await signInWithEmailAndPassword(auth, email, password);
    }

  } catch (error) {
    console.error(error);

    const messages = {
      "USERNAME_TAKEN": "اسم المستخدم مستخدم مسبقاً.",
      "auth/email-already-in-use": "هذا البريد مستخدم مسبقاً.",
      "auth/invalid-email": "البريد الإلكتروني غير صحيح.",
      "auth/weak-password": "كلمة المرور ضعيفة.",
      "auth/invalid-credential": "البريد أو كلمة المرور غير صحيحة.",
      "auth/user-not-found": "الحساب غير موجود.",
      "auth/wrong-password": "كلمة المرور غير صحيحة.",
      "auth/too-many-requests": "محاولات كثيرة. حاول لاحقاً.",
      "auth/network-request-failed": "تحقق من اتصال الإنترنت.",
      "permission-denied": "صلاحيات Firestore لا تسمح بهذه العملية."
    };

    showError(
      messages[error.code] ||
      messages[error.message] ||
      "تعذر إكمال العملية. حاول مرة ثانية."
    );

  } finally {
    button.disabled = false;
    button.textContent = isSignup
      ? "إنشاء الحساب"
      : "تسجيل الدخول";
  }
});

/* Google login */

$("googleButton").addEventListener("click", async () => {
  try {
    const provider = new GoogleAuthProvider();
    provider.setCustomParameters({
      prompt: "select_account"
    });

    await signInWithPopup(auth, provider);

  } catch (error) {
    console.error(error);

    const messages = {
      "auth/popup-closed-by-user": "تم إغلاق نافذة Google.",
      "auth/operation-not-allowed": "فعّل تسجيل Google من Firebase Authentication.",
      "auth/unauthorized-domain": "أضف نطاق موقعك إلى Authorized domains في Firebase.",
      "auth/network-request-failed": "تحقق من الإنترنت."
    };

    showError(
      messages[error.code] ||
      "تعذر تسجيل الدخول باستخدام Google."
    );
  }
});

/* Load user profile */

async function loadProfile(user) {
  const result = await getDocs(
    query(
      collection(db, "usernames"),
      where("uid", "==", user.uid)
    )
  );

  if (!result.empty) {
    const data = result.docs[0].data();

    currentProfile = {
      uid: user.uid,
      username: data.username || "",
      displayName: data.displayName ||
        user.displayName ||
        "مستخدم QAREEB"
    };

    return;
  }

  currentProfile = {
    uid: user.uid,
    username: "",
    displayName: user.displayName ||
      user.email?.split("@")[0] ||
      "مستخدم QAREEB"
  };
}

/* إشعارات الرسائل الجديدة */
function refreshNotificationButton() {
  const button = $("notificationsButton");
  const status = $("notificationsStatus");
  const action = $("notificationsButtonAction");
  if (!button || !status || !action) return;

  const supported = "Notification" in window && "serviceWorker" in navigator;
  if (!supported) {
    status.textContent = "غير مدعومة في هذا المتصفح";
    action.textContent = "غير متاح";
    return;
  }

  if (Notification.permission === "denied") {
    status.textContent = "ممنوعة من إعدادات المتصفح";
    action.textContent = "إعدادات المتصفح";
    return;
  }

  status.textContent = notificationsEnabled ? "تعمل عند وصول رسالة والموقع بالخلفية" : "متوقفة";
  action.textContent = notificationsEnabled ? "إيقاف" : "تفعيل";
}

async function initNotificationSystem() {
  if (!("serviceWorker" in navigator) || !window.isSecureContext) {
    refreshNotificationButton();
    return;
  }
  try {
    notificationRegistration = await navigator.serviceWorker.register("./service-worker.js");
  } catch (error) {
    console.warn("QAREEB service worker registration failed:", error);
  }
  refreshNotificationButton();
}

$("notificationsButton")?.addEventListener("click", async () => {
  if (!("Notification" in window) || !("serviceWorker" in navigator)) {
    toast("متصفحك لا يدعم إشعارات QAREEB.");
    return;
  }

  if (notificationsEnabled) {
    notificationsEnabled = false;
    localStorage.setItem("qareeb_notifications", "false");
    refreshNotificationButton();
    toast("تم إيقاف إشعارات الرسائل.");
    return;
  }

  if (!window.isSecureContext) {
    toast("الإشعارات تحتاج فتح QAREEB عبر اتصال HTTPS.");
    return;
  }

  try {
    // Request permission immediately from the button gesture before any awaited setup.
    let permission = Notification.permission;
    if (permission === "default") permission = await Notification.requestPermission();
    if (permission !== "granted") {
      toast(permission === "denied" ? "اسمح بالإشعارات من إعدادات الموقع في المتصفح." : "لم يتم تفعيل الإشعارات.");
      refreshNotificationButton();
      return;
    }
    if (!notificationRegistration) {
      notificationRegistration = await navigator.serviceWorker.register("./service-worker.js");
    }

    notificationsEnabled = true;
    localStorage.setItem("qareeb_notifications", "true");
    refreshNotificationButton();
    toast("تم تفعيل إشعارات الرسائل الجديدة.");
  } catch (error) {
    console.error("Notification permission:", error);
    toast("تعذر تفعيل الإشعارات. تحقق من إعدادات المتصفح.");
  }
});

async function showIncomingNotification(key, message, fallbackTitle) {
  if (!notificationsEnabled || !document.hidden || !currentUser) return;
  if (!("Notification" in window) || Notification.permission !== "granted") return;
  if (muted.has(key) || message.senderUid === currentUser.uid) return;

  try {
    const registration = notificationRegistration || await navigator.serviceWorker.ready;
    const title = safeText(message.senderName || fallbackTitle || "رسالة جديدة");
    const body = safeText(message.text || "وصلك إشعار برسالة جديدة.").slice(0, 120);
    await registration.showNotification(title, {
      body,
      tag: `qareeb-${key}`,
      renotify: true,
      data: { url: "./" }
    });
  } catch (error) {
    console.warn("Could not show QAREEB notification:", error);
  }
}

function syncNotificationWatchers(items, kind) {
  if (!currentUser) return;
  const prefix = kind === "group" ? "group:" : "chat:";
  const wanted = new Set();

  for (const item of items) {
    if (!item?.id) continue;
    const key = kind === "group" ? `group:${item.id}` : item.id;
    const watcherKey = `${prefix}${item.id}`;
    wanted.add(watcherKey);
    if (notificationWatchers.has(watcherKey)) continue;

    const messagesRef = collection(
      db,
      kind === "group" ? "groups" : "conversations",
      item.id,
      "messages"
    );
    const latestQuery = query(messagesRef, orderBy("createdAt", "desc"), limit(1));
    const state = { ready: false, lastId: null, unsubscribe: null };

    state.unsubscribe = onSnapshot(latestQuery, { includeMetadataChanges: true }, snapshot => {
      // Wait for the server's first snapshot so old cached messages do not notify as new.
      if (!state.ready && snapshot.metadata.fromCache) return;
      const latestDoc = snapshot.docs[0];
      const latest = latestDoc ? { id: latestDoc.id, ...latestDoc.data() } : null;
      if (!state.ready) {
        state.ready = true;
        state.lastId = latest?.id || null;
        return;
      }
      if (!latest || latest.id === state.lastId) return;
      state.lastId = latest.id;
      const title = kind === "group" ? safeText(item.name || "مجموعة") : "رسالة جديدة";
      showIncomingNotification(key, latest, title);
    }, error => {
      console.warn("QAREEB notification listener:", error);
    });

    notificationWatchers.set(watcherKey, state);
  }

  for (const [watcherKey, state] of notificationWatchers) {
    if (watcherKey.startsWith(prefix) && !wanted.has(watcherKey)) {
      state.unsubscribe?.();
      notificationWatchers.delete(watcherKey);
    }
  }
}

function stopNotificationWatchers() {
  for (const state of notificationWatchers.values()) state.unsubscribe?.();
  notificationWatchers.clear();
}

/* Authentication state */

onAuthStateChanged(auth, async user => {
  currentUser = user;

  hide($("loadingScreen"));

  if (!user) {
    currentProfile = null;
    show($("authView"));
    hide($("mainView"));
    hide($("chatView"));

    if (unsubscribeChats) unsubscribeChats();
    if (unsubscribeMessages) unsubscribeMessages();
    if (unsubscribeGroups) unsubscribeGroups();
    stopNotificationWatchers();

    return;
  }

  try {
    await loadProfile(user);
    await updateInterface();
    await initNotificationSystem();

    hide($("authView"));
    hide($("chatView"));
    show($("mainView"));

    startChatListener();
    startGroupListener();

  } catch (error) {
    console.error(error);
    toast("تعذر تحميل الحساب. تحقق من صلاحيات Firestore.");
  }
});

/* Update interface */

async function updateInterface() {
  if (!currentProfile) return;

  const name = currentProfile.displayName;
  const username = currentProfile.username;

  $("headerWelcome").textContent = name;
  $("homeWelcome").textContent = `أهلاً ${name}`;
  $("homeUsername").textContent = username
    ? `@${username}`
    : "لم يتم تحديد اسم مستخدم";

  $("profileName").textContent = name;
  $("profileUsername").textContent = username
    ? `@${username}`
    : "";

  $("profileAvatar").textContent =
    name.charAt(0).toUpperCase();

  $("hideLastSeen").checked =
    await loadLastSeenSetting();
}

/* Navigation */

function openPage(pageId) {
  document.querySelectorAll(".app-page").forEach(page => {
    page.classList.toggle("active", page.id === pageId);
  });

  document.querySelectorAll(".nav-item").forEach(button => {
    button.classList.toggle(
      "active",
      button.dataset.page === pageId
    );
  });

  renderChats();
}

document.querySelectorAll("[data-page]").forEach(button => {
  button.addEventListener("click", () => {
    openPage(button.dataset.page);
  });
});

$("homeSearchButton").addEventListener("click", () => {
  openPage("searchPage");
});

$("headerProfileButton").addEventListener("click", () => {
  openPage("accountPage");
});

/* Search users */

async function searchUser() {
  const username = normalizeUsername(
    $("searchUsername").value
  );

  $("searchMessage").textContent = "";
  $("searchResult").replaceChildren();

  if (!validUsername(username)) {
    $("searchMessage").textContent =
      "اكتب اسم مستخدم صحيحاً من 4 أحرف على الأقل.";
    return;
  }

  $("searchMessage").textContent = "جاري البحث...";

  try {
    const result = await getDoc(
      doc(db, "usernames", username)
    );

    $("searchMessage").textContent = "";

    if (!result.exists()) {
      $("searchMessage").textContent =
        "لم نعثر على حساب بهذا الاسم.";
      return;
    }

    const profile = result.data();

    if (profile.uid === currentUser.uid) {
      $("searchMessage").textContent =
        "هذا حسابك الشخصي.";
      return;
    }

    renderSearchResult(profile);

  } catch (error) {
    console.error(error);
    $("searchMessage").textContent =
      "تعذر البحث. تحقق من اتصالك وصلاحيات Firestore.";
  }
}

function renderSearchResult(profile) {
  const card = document.createElement("div");
  card.className = "profile-card";

  const avatar = document.createElement("div");
  avatar.className = "profile-avatar";
  avatar.textContent =
    safeText(profile.displayName || "Q").charAt(0);

  const name = document.createElement("h3");
  name.textContent = safeText(profile.displayName);

  const username = document.createElement("p");
  username.textContent = "@" + safeText(profile.username);

  const button = document.createElement("button");
  button.className = "primary-button";
  button.textContent = "بدء المحادثة";

  button.addEventListener("click", () => {
    openChat(profile);
  });

  card.append(avatar, name, username, button);
  $("searchResult").append(card);
}

$("searchButton").addEventListener("click", searchUser);

$("searchUsername").addEventListener("keydown", event => {
  if (event.key === "Enter") searchUser();
});

/* Open online conversation */

async function openChat(profile) {
  if (!currentUser || !profile.uid) return;

  if (profile.uid === currentUser.uid) {
    toast("لا يمكنك فتح محادثة مع نفسك.");
    return;
  }

  try {
    activeGroup = null;
    const blockedRef = doc(
      db,
      "users",
      currentUser.uid,
      "blocked",
      profile.uid
    );

    const blocked = await getDoc(blockedRef);

    if (blocked.exists()) {
      toast("هذا الحساب موجود في قائمة الحظر عندك.");
      return;
    }

    const id = conversationId(profile.uid);
    const ref = doc(db, "conversations", id);
    const existing = await getDoc(ref);

    if (!existing.exists()) {
      await setDoc(ref, {
        participants: [
          currentUser.uid,
          profile.uid
        ],
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp()
      });
    }

    activeConversation = id;
    activeContact = profile;
    $("manageActiveGroupButton")?.classList.add("hidden");

    $("chatName").textContent =
      profile.displayName || "مستخدم QAREEB";

    $("chatUsername").textContent =
      "@" + safeText(profile.username);

    $("chatAvatar").textContent =
      safeText(profile.displayName || "Q").charAt(0);

    hide($("mainView"));
    show($("chatView"));
    refreshChatTools();
    applyChatBackground();

    startMessageListener();

  } catch (error) {
    console.error(error);
    toast("تعذر فتح المحادثة. تحقق من صلاحيات Firestore.");
  }
}

/* Messages listener */
function activeMessagesRef() {
  return activeGroup
    ? collection(db, "groups", activeGroup.id, "messages")
    : collection(db, "conversations", activeConversation, "messages");
}

function startMessageListener() {
  installChatSearch();
  if (unsubscribeMessages) unsubscribeMessages();
  const messagesQuery = query(activeMessagesRef(), orderBy("createdAt", "asc"));
  unsubscribeMessages = onSnapshot(messagesQuery, snapshot => {
    messageCache = snapshot.docs.map(d => ({ id: d.id, ...d.data() }));
    renderMessages();
    renderPinnedBanner();
  }, error => {
    console.error(error);
    toast("تعذر تحميل الرسائل. تحقق من قواعد Firestore.");
  });
  startTypingListener();
}

function renderMessages() {
  const container = $("messages");
  if (!container) return;
  container.replaceChildren();
  const term = chatSearchTerm.trim().toLowerCase();
  const visible = messageCache.filter(m => !term || safeText(m.text).toLowerCase().includes(term));
  if (!visible.length) {
    const empty = document.createElement("div");
    empty.className = "empty-state";
    empty.textContent = term ? "ماكو رسائل تطابق البحث." : "ابدأ المحادثة برسالة جديدة.";
    container.append(empty);
    return;
  }
  visible.forEach(renderMessage);
  renderPinnedBanner();
  applyChatBackground();
  container.scrollTop = container.scrollHeight;
}

function renderMessage(message) {
  const container = $("messages");
  const mine = message.senderUid === currentUser.uid;
  const bubble = document.createElement("div");
  bubble.id = `message-${message.id}`;
  bubble.style.maxWidth = "86%";
  bubble.style.width = "fit-content";
  bubble.style.padding = "11px 14px";
  bubble.style.borderRadius = "17px";
  bubble.style.marginInlineStart = mine ? "auto" : "0";
  bubble.style.marginInlineEnd = mine ? "0" : "auto";
  bubble.style.marginBottom = "10px";
  bubble.style.background = mine ? "linear-gradient(135deg,#7046ce,#9b78f2)" : "#261c36";

  if (message.replyTo?.text) {
    const quoted = document.createElement("div");
    quoted.textContent = `↪ ${message.replyTo.senderName || "رد على رسالة"}: ${message.replyTo.text}`;
    quoted.style.cssText = "padding:7px 9px;margin-bottom:7px;border-right:3px solid #d5b8ff;background:#0002;border-radius:8px;font-size:12px;opacity:.9";
    bubble.append(quoted);
  }
  const text = document.createElement("div");
  text.textContent = safeText(message.text);
  text.style.whiteSpace = "pre-wrap";
  text.style.overflowWrap = "anywhere";
  const time = document.createElement("small");
  time.textContent = formatTime(message.createdAt) + (message.editedAt ? " · معدّلة" : "");
  time.style.cssText = "display:block;opacity:.7;font-size:10px;margin-top:4px";
  bubble.append(text, time);

  const actions = document.createElement("div");
  actions.style.cssText = "display:flex;gap:7px;flex-wrap:wrap;margin-top:7px";
  const makeAction = (label, handler) => {
    const b = document.createElement("button"); b.type = "button"; b.textContent = label;
    b.style.cssText = "border:0;border-radius:14px;padding:4px 8px;background:#ffffff20;color:inherit;font-size:12px";
    b.addEventListener("click", handler); actions.append(b);
  };
  makeAction("رد", () => setReplyTarget(message));
  makeAction(pinnedMessages[activeChatKey()] === message.id ? "إلغاء التثبيت" : "تثبيت", () => pinMessage(message));
  makeAction("❤️", () => toggleReaction(message, "❤️"));
  makeAction("😂", () => toggleReaction(message, "😂"));
  makeAction("👍", () => toggleReaction(message, "👍"));
  makeAction("🔥", () => toggleReaction(message, "🔥"));
  if (mine) {
    makeAction("تعديل", () => editMessage(message));
    makeAction("حذف", () => removeMessage(message));
  }
  bubble.append(actions);
  const reactions = message.reactions || {};
  const summary = Object.entries(reactions).reduce((acc, [uid, emoji]) => {
    if (emoji) acc[emoji] = (acc[emoji] || 0) + 1;
    return acc;
  }, {});
  if (Object.keys(summary).length) {
    const line = document.createElement("div");
    line.textContent = Object.entries(summary).map(([emoji, count]) => `${emoji} ${count}`).join("   ");
    line.style.cssText = "font-size:12px;margin-top:6px"; bubble.append(line);
  }
  container.append(bubble);
}

function setReplyTarget(message) {
  replyTarget = { id: message.id, text: safeText(message.text).slice(0, 180), senderName: message.senderName || "مستخدم" };
  $("replyText").textContent = `الرد على ${replyTarget.senderName}: ${replyTarget.text}`;
  show($("replyPreview"));
  $("messageInput").focus();
}

$("cancelReplyButton")?.addEventListener("click", () => {
  replyTarget = null; hide($("replyPreview"));
});

async function toggleReaction(message, emoji) {
  try {
    const ref = doc(activeMessagesRef(), message.id);
    const existing = message.reactions?.[currentUser.uid];
    await updateDoc(ref, { [`reactions.${currentUser.uid}`]: existing === emoji ? "" : emoji });
  } catch (error) { console.error(error); toast("تعذر تسجيل التفاعل. قد تحتاج تحديث قواعد Firestore."); }
}

async function editMessage(message) {
  const next = prompt("عدّل رسالتك:", safeText(message.text));
  if (next === null) return;
  const text = next.trim();
  if (!text || text.length > 4000) return toast("الرسالة لازم تكون بين حرف واحد و4000 حرف.");
  try { await updateDoc(doc(activeMessagesRef(), message.id), { text, editedAt: serverTimestamp() }); }
  catch (error) { console.error(error); toast("تعذر تعديل الرسالة."); }
}

async function removeMessage(message) {
  if (!confirm("تريد حذف هذه الرسالة؟")) return;
  try { await deleteDoc(doc(activeMessagesRef(), message.id)); }
  catch (error) { console.error(error); toast("تعذر حذف الرسالة."); }
}

/* البحث داخل المحادثة */
function installChatSearch() {
  if ($("chatMessageSearch")) return;
  const input = document.createElement("input");
  input.id = "chatMessageSearch"; input.type = "search"; input.placeholder = "ابحث داخل هذه المحادثة...";
  input.style.cssText = "width:calc(100% - 24px);margin:8px 12px;padding:10px;border-radius:12px;border:1px solid #59456f;background:#21182d;color:white;box-sizing:border-box";
  input.addEventListener("input", () => { chatSearchTerm = input.value; renderMessages(); });
  $("chatView").insertBefore(input, $("messages"));
}

/* مؤشر الكتابة عبر Firestore */
function typingCollectionRef() {
  return activeGroup ? collection(db, "groups", activeGroup.id, "typing") : collection(db, "conversations", activeConversation, "typing");
}
function startTypingListener() {
  if (unsubscribeTyping) unsubscribeTyping();
  const ref = typingCollectionRef();
  unsubscribeTyping = onSnapshot(ref, snap => {
    const someone = snap.docs.some(d => d.id !== currentUser.uid && d.data().isTyping === true);
    const status = $("typingStatus");
    if (status) status.textContent = someone ? "يكتب الآن..." : "";
  }, err => console.warn("typing listener", err));
}
async function writeTyping(isTyping) {
  if (!currentUser || (!activeConversation && !activeGroup)) return;
  try {
    await setDoc(doc(typingCollectionRef(), currentUser.uid), { uid: currentUser.uid, isTyping, updatedAt: serverTimestamp() });
  } catch (err) { console.warn("typing write", err); }
}

$("messageInput")?.addEventListener("input", () => {
  if (typingWriteTimer) clearTimeout(typingWriteTimer);
  writeTyping(true);
  typingWriteTimer = setTimeout(() => writeTyping(false), 1800);
});

/* Send message */

$("sendForm").addEventListener("submit", async event => {
  event.preventDefault();

  const text = $("messageInput").value.trim();

  if (!text || (!activeConversation && !activeGroup) || !currentUser) {
    return;
  }

  $("sendButton").disabled = true;

  try {
    const messagesRef = activeGroup
      ? collection(db, "groups", activeGroup.id, "messages")
      : collection(db, "conversations", activeConversation, "messages");

    await addDoc(messagesRef, {
      senderUid: currentUser.uid,
      senderName: currentProfile.displayName,
      ...(activeGroup ? { senderUsername: currentProfile.username || "" } : {}),
      text,
      ...(replyTarget ? { replyTo: replyTarget } : {}),
      reactions: {},
      createdAt: serverTimestamp()
    });

    if (!activeGroup) {
      await updateDoc(
        doc(db, "conversations", activeConversation),
        {
          updatedAt: serverTimestamp(),
          lastMessage: text
        }
      );
    }

    $("messageInput").value = "";
    replyTarget = null; hide($("replyPreview"));
    writeTyping(false);

  } catch (error) {
    console.error(error);
    toast("تعذر إرسال الرسالة. تحقق من قواعد Firestore.");
  } finally {
    $("sendButton").disabled = false;
  }
});

/* Back from chat */

$("backButton").addEventListener("click", () => {
  if (unsubscribeMessages) { unsubscribeMessages(); unsubscribeMessages = null; }
  if (unsubscribeTyping) { unsubscribeTyping(); unsubscribeTyping = null; }
  if (typingWriteTimer) clearTimeout(typingWriteTimer);
  replyTarget = null; messageCache = []; chatSearchTerm = "";
  const searchInput = $("chatMessageSearch"); if (searchInput) searchInput.remove();

  activeConversation = null;
  activeContact = null;
  activeGroup = null;

  hide($("chatView"));
  show($("mainView"));
  refreshChatTools();

  renderChats();
});

/* Conversations list */

function startChatListener() {
  if (unsubscribeChats) unsubscribeChats();

  const conversationsQuery = query(
    collection(db, "conversations"),
    where("participants", "array-contains", currentUser.uid)
  );

  unsubscribeChats = onSnapshot(
    conversationsQuery,
    snapshot => {
      allChats = snapshot.docs.map(item => ({
        id: item.id,
        ...item.data()
      }));
      syncNotificationWatchers(allChats, "chat");

      allChats.sort((a, b) => {
        const first = a.updatedAt?.toMillis?.() || 0;
        const second = b.updatedAt?.toMillis?.() || 0;
        return second - first;
      });

      renderChats();
    },
    error => {
      console.error(error);
      toast("تعذر تحميل المحادثات.");
    }
  );
}

async function renderChats() {
  if (!currentUser) return;

  const container = $("chatList");
  const recent = $("homeRecentChats");

  if (!container || !recent) return;

  container.replaceChildren();
  recent.replaceChildren();

  let chats = [...allChats];

  const filterText = $("chatFilter")?.value
    ?.trim()
    .toLowerCase() || "";

  if (chatFilter === "favorites") {
    chats = chats.filter(chat =>
      favorites.has(chat.id)
    );
  }

  if (chatFilter === "archived") {
    chats = chats.filter(chat =>
      archived.has(chat.id)
    );
  } else {
    chats = chats.filter(chat =>
      !archived.has(chat.id)
    );
  }

  const prepared = [];

  for (const chat of chats) {
    const otherUid = chat.participants?.find(
      uid => uid !== currentUser.uid
    );

    if (!otherUid) continue;

    try {
      const profileQuery = query(
        collection(db, "usernames"),
        where("uid", "==", otherUid)
      );

      const result = await getDocs(profileQuery);

      if (result.empty) continue;

      const profile = result.docs[0].data();

      if (filterText &&
          !safeText(profile.displayName).toLowerCase().includes(filterText) &&
          !safeText(profile.username).toLowerCase().includes(filterText)) {
        continue;
      }

      prepared.push({ chat, profile });

    } catch (error) {
      console.error(error);
    }
  }

  if (prepared.length === 0) {
    const empty = document.createElement("div");
    empty.className = "empty-state";
    empty.textContent = chatFilter === "archived"
      ? "الأرشيف فارغ."
      : "ما عندك محادثات حالياً.";

    container.append(empty);

    const homeEmpty = empty.cloneNode(true);
    recent.append(homeEmpty);
    return;
  }

  for (const item of prepared) {
    container.append(createChatCard(item.chat, item.profile));
  }

  for (const item of prepared.slice(0, 3)) {
    recent.append(createChatCard(item.chat, item.profile));
  }
}

function createChatCard(chat, profile) {
  const card = document.createElement("div");
  card.className = "setting-item";
  card.style.cursor = "pointer";
  card.style.flexWrap = "wrap";

  const avatar = document.createElement("span");
  avatar.textContent = safeText(profile.displayName || "Q").charAt(0);

  const details = document.createElement("div");
  details.style.flex = "1";
  details.style.minWidth = "110px";

  const name = document.createElement("strong");
  name.textContent = safeText(profile.displayName);

  const last = document.createElement("small");
  last.textContent = safeText(chat.lastMessage || "ابدأ المحادثة");
  details.append(name, last);

  const open = document.createElement("button");
  open.className = "primary-button";
  open.textContent = "فتح";
  open.addEventListener("click", event => { event.stopPropagation(); openChat(profile); });

  const actions = document.createElement("div");
  actions.style.cssText = "display:flex;gap:6px;flex-wrap:wrap;width:100%;margin-top:6px";
  const smallAction = (label, handler) => {
    const button = document.createElement("button");
    button.type = "button"; button.textContent = label;
    button.style.cssText = "border:1px solid #70578e;border-radius:12px;padding:5px 9px;background:#ffffff0d;color:inherit;font-size:11px";
    button.addEventListener("click", event => { event.stopPropagation(); handler(); });
    actions.append(button);
  };
  smallAction(favorites.has(chat.id) ? "★" : "☆", () => toggleFavoriteById(chat.id));
  smallAction(archived.has(chat.id) ? "إلغاء الأرشفة" : "أرشفة", () => toggleArchiveById(chat.id));
  smallAction(muted.has(chat.id) ? "إلغاء الكتم" : "كتم", () => toggleMuteById(chat.id));
  if (muted.has(chat.id)) {
    const mutedLabel = document.createElement("small");
    mutedLabel.textContent = "مكتومة"; mutedLabel.style.color = "#c9a9ff";
    actions.append(mutedLabel);
  }

  card.append(avatar, details, open, actions);
  card.addEventListener("click", () => openChat(profile));
  return card;
}

/* Chat filtering */

document.querySelectorAll("[data-chat-filter]").forEach(button => {
  button.addEventListener("click", () => {
    chatFilter = button.dataset.chatFilter;

    document.querySelectorAll("[data-chat-filter]").forEach(tab => {
      tab.classList.toggle("active", tab === button);
    });

    renderChats();
  });
});

$("chatFilter").addEventListener("input", renderChats);

/* Favorites and archive */

async function toggleCurrentFavorite() {
  if (!activeConversation) return;
  toggleFavoriteById(activeConversation);
  toast(favorites.has(activeConversation) ? "تمت الإضافة إلى المفضلة." : "تمت الإزالة من المفضلة.");
}

async function toggleCurrentArchive() {
  if (!activeConversation) return;
  toggleArchiveById(activeConversation);
  toast(archived.has(activeConversation) ? "تمت أرشفة المحادثة." : "تم إلغاء الأرشفة.");
}

$("favoriteChatButton")?.addEventListener("click", toggleCurrentFavorite);
$("archiveChatButton")?.addEventListener("click", toggleCurrentArchive);
$("muteChatButton")?.addEventListener("click", () => {
  if (activeConversation) toggleMuteById(activeConversation);
});
$("backgroundChatButton")?.addEventListener("click", changeChatBackground);

/* Last seen privacy */

async function loadLastSeenSetting() {
  try {
    const result = await getDoc(
      doc(db, "users", currentUser.uid)
    );

    return result.data()?.privacy?.hideLastSeen === true;
  } catch (error) {
    console.error(error);
    return false;
  }
}

$("hideLastSeen").addEventListener("change", async event => {
  try {
    await setDoc(
      doc(db, "users", currentUser.uid),
      {
        privacy: {
          hideLastSeen: event.target.checked
        }
      },
      { merge: true }
    );

    toast("تم تحديث إعداد الخصوصية.");

  } catch (error) {
    console.error(error);
    toast("تعذر حفظ إعداد الخصوصية.");
    event.target.checked = !event.target.checked;
  }
});

/* Edit profile */

$("editProfileButton").addEventListener("click", () => {
  const newName = prompt(
    "اكتب الاسم الظاهر الجديد:",
    currentProfile.displayName
  );

  if (!newName?.trim()) return;

  updateDisplayName(newName.trim());
});

async function updateDisplayName(name) {
  try {
    await updateProfile(currentUser, {
      displayName: name
    });

    currentProfile.displayName = name;

    if (currentProfile.username) {
      await setDoc(
        doc(db, "usernames", currentProfile.username),
        {
          displayName: name,
          updatedAt: serverTimestamp()
        },
        { merge: true }
      );
    }

    await setDoc(
      doc(db, "users", currentUser.uid),
      {
        displayName: name
      },
      { merge: true }
    );

    await updateInterface();
    toast("تم تحديث الاسم.");

  } catch (error) {
    console.error(error);
    toast("تعذر تحديث الاسم.");
  }
}

/* Block user */

$("blockedUsersButton").addEventListener("click", async () => {
  try {
    const result = await getDocs(
      collection(db, "users", currentUser.uid, "blocked")
    );

    if (result.empty) {
      toast("قائمة الحظر فارغة.");
      return;
    }

    const names = result.docs.map(item =>
      item.data().displayName ||
      item.data().username ||
      item.id
    );

    alert("الحسابات المحظورة:\n" + names.join("\n"));

  } catch (error) {
    console.error(error);
    toast("تعذر تحميل قائمة الحظر.");
  }
});

async function blockCurrentUser() {
  if (!activeContact || !currentUser) return;

  const confirmed = confirm(
    "هل تريد حظر هذا الحساب؟"
  );

  if (!confirmed) return;

  try {
    await setDoc(
      doc(
        db,
        "users",
        currentUser.uid,
        "blocked",
        activeContact.uid
      ),
      {
        uid: activeContact.uid,
        username: activeContact.username || "",
        displayName: activeContact.displayName || "",
        createdAt: serverTimestamp()
      }
    );

    toast("تم حظر الحساب.");

    $("backButton").click();

  } catch (error) {
    console.error(error);
    toast("تعذر حظر الحساب.");
  }
}

/* Logout */

$("logoutButton").addEventListener("click", async () => {
  const confirmed = confirm("هل تريد تسجيل الخروج؟");

  if (!confirmed) return;

  try {
    if (unsubscribeChats) unsubscribeChats();
    if (unsubscribeMessages) unsubscribeMessages();
    if (unsubscribeGroups) unsubscribeGroups();
    stopNotificationWatchers();

    await signOut(auth);

    toast("تم تسجيل الخروج.");

  } catch (error) {
    console.error(error);
    toast("تعذر تسجيل الخروج.");
  }
});

/* Groups */

let allGroups = [];

function startGroupListener() {
  if (unsubscribeGroups) unsubscribeGroups();
  if (!currentUser) return;

  const groupsQuery = query(
    collection(db, "groups"),
    where("memberUids", "array-contains", currentUser.uid)
  );

  unsubscribeGroups = onSnapshot(
    groupsQuery,
    snapshot => {
      allGroups = snapshot.docs.map(item => ({
        id: item.id,
        ...item.data()
      }));
      syncNotificationWatchers(allGroups, "group");

      allGroups.sort((a, b) => {
        const first = a.updatedAt?.toMillis?.() || 0;
        const second = b.updatedAt?.toMillis?.() || 0;
        return second - first;
      });

      renderGroups();
    },
    error => {
      console.error("Groups listener:", error);
      toast("تعذر تحميل المجموعات. تحقق من قواعد Firestore.");
    }
  );
}

function renderGroups() {
  const container = $("groupsList");
  if (!container) return;

  container.replaceChildren();

  if (!allGroups.length) {
    const empty = document.createElement("div");
    empty.className = "empty-state";
    empty.innerHTML = "<span>♧</span><p>ما عندك مجموعات حالياً. أنشئ مجموعة أو انضم لمجموعة.</p>";
    container.append(empty);
    return;
  }

  allGroups.forEach(group => {
    const card = document.createElement("div");
    card.className = "setting-item";
    card.style.cursor = "pointer";
    card.style.marginBottom = "10px";

    const avatar = document.createElement("span");
    avatar.className = "profile-avatar";
    avatar.style.width = "42px";
    avatar.style.height = "42px";
    avatar.textContent = safeText(group.name || "م").trim().charAt(0) || "م";

    const details = document.createElement("div");
    details.style.flex = "1";
    details.style.minWidth = "0";

    const name = document.createElement("strong");
    name.textContent = safeText(group.name || "مجموعة");

    const info = document.createElement("small");
    info.textContent = `${Array.isArray(group.memberUids) ? group.memberUids.length : 0} أعضاء · ${group.isPublic ? "عامة" : "خاصة"}`;

    details.append(name, info);

    const actions = document.createElement("div");
    actions.style.display = "flex";
    actions.style.gap = "6px";
    actions.style.flexWrap = "wrap";

    const copyCode = document.createElement("button");
    copyCode.className = "secondary-button";
    copyCode.type = "button";
    copyCode.textContent = "نسخ الرمز";
    copyCode.addEventListener("click", async event => {
      event.stopPropagation();
      const code = safeText(group.inviteCode || group.id);
      try {
        await navigator.clipboard.writeText(code);
        toast("تم نسخ رمز الدعوة.");
      } catch (_) {
        toast(`رمز الدعوة: ${code}`);
      }
    });

    const open = document.createElement("button");
    open.className = "primary-button";
    open.type = "button";
    open.textContent = "فتح";
    open.addEventListener("click", event => {
      event.stopPropagation();
      openGroup(group);
    });

    const manage = document.createElement("button");
    manage.className = "secondary-button";
    manage.type = "button";
    manage.textContent = "إدارة";
    manage.addEventListener("click", event => {
      event.stopPropagation();
      openGroupManagement(group);
    });
    actions.append(copyCode, open);
    if (isGroupAdmin(group)) actions.append(manage);
    card.append(avatar, details, actions);
    card.addEventListener("click", () => openGroup(group));
    container.append(card);
  });
}

function showGroupForm(mode) {
  const isCreate = mode === "create";
  const content = $("modalContent");
  content.replaceChildren();

  const title = document.createElement("h2");
  title.textContent = isCreate ? "إنشاء مجموعة" : "الانضمام لمجموعة";

  const description = document.createElement("p");
  description.textContent = isCreate
    ? "أنشئ مساحة تجمعك بأصدقائك."
    : "أدخل رمز المجموعة الذي وصلك من منشئها.";

  content.append(title, description);

  const form = document.createElement("form");
  form.style.display = "grid";
  form.style.gap = "12px";

  const nameInput = document.createElement("input");
  nameInput.type = "text";
  nameInput.maxLength = 40;
  nameInput.placeholder = "اسم المجموعة";
  nameInput.required = true;
  nameInput.className = "form-input";

  const privacyWrap = document.createElement("label");
  privacyWrap.style.display = isCreate ? "flex" : "none";
  privacyWrap.style.alignItems = "center";
  privacyWrap.style.gap = "8px";

  const publicInput = document.createElement("input");
  publicInput.type = "checkbox";
  publicInput.checked = true;

  const privacyText = document.createElement("span");
  privacyText.textContent = "مجموعة عامة (يمكن للأعضاء الانضمام برمزها)";
  privacyWrap.append(publicInput, privacyText);

  const submit = document.createElement("button");
  submit.className = "primary-button";
  submit.type = "submit";
  submit.textContent = isCreate ? "إنشاء المجموعة" : "انضمام";

  const error = document.createElement("p");
  error.className = "error-message";

  if (isCreate) {
    form.append(nameInput, privacyWrap);
  } else {
    nameInput.placeholder = "رمز المجموعة";
    nameInput.dir = "ltr";
    form.append(nameInput);
  }
  form.append(error, submit);
  content.append(form);
  show($("modalOverlay"));

  form.addEventListener("submit", async event => {
    event.preventDefault();
    const value = nameInput.value.trim();
    if (!value) return;

    submit.disabled = true;
    error.textContent = "";

    try {
      if (isCreate) {
        if (value.length < 3) {
          error.textContent = "اسم المجموعة لازم يكون 3 أحرف على الأقل.";
          return;
        }

        const groupRef = doc(collection(db, "groups"));
        const inviteRef = doc(db, "inviteCodes", groupRef.id);
        const batch = writeBatch(db);

        batch.set(groupRef, {
          name: value,
          isPublic: publicInput.checked,
          creatorUid: currentUser.uid,
          adminUids: [currentUser.uid],
          memberUids: [currentUser.uid],
          inviteCode: groupRef.id,
          createdAt: serverTimestamp(),
          updatedAt: serverTimestamp()
        });

        // Create the invite-code index atomically with the group.
        batch.set(inviteRef, {
          groupId: groupRef.id,
          creatorUid: currentUser.uid,
          createdAt: serverTimestamp()
        });

        await batch.commit();

        hide($("modalOverlay"));
        toast(`تم إنشاء المجموعة. رمز الدعوة: ${groupRef.id}`);
        openGroup({
          id: groupRef.id,
          name: value,
          isPublic: publicInput.checked,
          creatorUid: currentUser.uid,
          adminUids: [currentUser.uid],
          memberUids: [currentUser.uid],
          inviteCode: groupRef.id
        });
      } else {
        const inviteCode = value.trim();
        const inviteSnap = await getDoc(doc(db, "inviteCodes", inviteCode));

        if (!inviteSnap.exists()) {
          error.textContent = "رمز الدعوة غير صحيح أو لم يعد متاحاً.";
          return;
        }

        const groupId = inviteSnap.data().groupId;
        if (!groupId) {
          error.textContent = "رمز الدعوة غير صالح.";
          return;
        }

        const groupRef = doc(db, "groups", groupId);

        // arrayUnion is safe for repeated attempts and Firestore rules
        // verify the invite document before allowing private-group joins.
        await updateDoc(groupRef, {
          memberUids: arrayUnion(currentUser.uid),
          updatedAt: serverTimestamp()
        });

        const groupSnap = await getDoc(groupRef);
        if (!groupSnap.exists()) {
          error.textContent = "المجموعة لم تعد موجودة.";
          return;
        }

        hide($("modalOverlay"));
        toast("تم الانضمام للمجموعة.");
        openGroup({ id: groupId, ...groupSnap.data() });
      }
    } catch (error) {
      console.error("Group action:", error);
      const code = error.code || "";
      error && (error.message || code);
      const msg = code === "permission-denied"
        ? "صلاحيات Firestore لا تسمح بهذه العملية. راجع قواعد groups."
        : "تعذر إكمال العملية. تأكد من الرمز واتصال الإنترنت.";
      const errorBox = form.querySelector(".error-message");
      if (errorBox) errorBox.textContent = msg;
    } finally {
      submit.disabled = false;
    }
  });
}


/* إدارة المجموعات */
function isGroupOwner(group) {
  return !!group && group.creatorUid === currentUser?.uid;
}
function isGroupAdmin(group) {
  return !!group && Array.isArray(group.adminUids) && group.adminUids.includes(currentUser?.uid);
}
function groupActionButton(label, handler, primary=false) {
  const b=document.createElement("button");
  b.type="button"; b.textContent=label;
  b.className=primary ? "primary-button" : "secondary-button";
  b.addEventListener("click", handler);
  return b;
}
async function loadGroupMemberProfiles(group) {
  const members = Array.isArray(group.memberUids) ? group.memberUids : [];
  const rows=[];
  for (const uid of members) {
    try {
      const q=query(collection(db,"usernames"),where("uid","==",uid),limit(1));
      const snap=await getDocs(q);
      const data=snap.empty ? {} : snap.docs[0].data();
      rows.push({uid, username:data.username || "", displayName:data.displayName || "عضو"});
    } catch(e) { rows.push({uid, username:"", displayName:"عضو"}); }
  }
  return rows;
}
function openGroupManagement(group) {
  if (!group || !currentUser) return;
  if (!isGroupAdmin(group)) return toast("إدارة المجموعة للمشرفين وصاحب المجموعة فقط.");
  const content=$("modalContent"); content.replaceChildren();
  const title=document.createElement("h2"); title.textContent="إدارة المجموعة";
  const subtitle=document.createElement("p");
  subtitle.textContent=`${safeText(group.name)} · ${group.memberUids?.length || 0} أعضاء`;
  content.append(title,subtitle);
  const controls=document.createElement("div");
  controls.style.cssText="display:flex;gap:8px;flex-wrap:wrap;margin:12px 0";
  controls.append(
    groupActionButton("إضافة عضو باليوزر",()=>addGroupMember(group),true),
    groupActionButton("تعديل الاسم",()=>renameGroup(group)),
    groupActionButton("تحديث القائمة",()=>openGroupManagement(group))
  );
  content.append(controls);
  const listTitle=document.createElement("h3"); listTitle.textContent="الأعضاء والمشرفون";
  content.append(listTitle);
  const list=document.createElement("div"); list.style.cssText="display:grid;gap:9px";
  content.append(list);
  show($("modalOverlay"));
  loadGroupMemberProfiles(group).then(members=>{
    list.replaceChildren();
    members.forEach(member=>{
      const row=document.createElement("div");
      row.className="setting-item";
      row.style.cssText="display:flex;gap:8px;align-items:center;flex-wrap:wrap";
      const info=document.createElement("div"); info.style.flex="1";
      const name=document.createElement("strong"); name.textContent=member.displayName;
      const user=document.createElement("small"); user.textContent=member.username ? "@"+member.username : member.uid.slice(0,8);
      const role=document.createElement("small");
      const owner=member.uid===group.creatorUid;
      const admin=(group.adminUids||[]).includes(member.uid);
      role.textContent=owner ? "صاحب المجموعة" : admin ? "مشرف" : "عضو";
      role.style.cssText="display:block;color:#c9a9ff";
      info.append(name,user,role); row.append(info);
      if (!owner && isGroupOwner(group)) {
        row.append(groupActionButton(admin?"إزالة الإشراف":"تعيين مشرف",()=>toggleGroupAdmin(group,member.uid,!admin)));
      }
      if (!owner && isGroupAdmin(group)) {
        row.append(groupActionButton("طرد",()=>removeGroupMember(group,member.uid)));
      }
      list.append(row);
    });
  });
  if (isGroupOwner(group)) {
    const danger=document.createElement("div");
    danger.style.cssText="display:flex;gap:8px;flex-wrap:wrap;margin-top:16px";
    danger.append(
      groupActionButton("نقل الملكية",()=>transferGroupOwnership(group)),
      groupActionButton("حذف المجموعة",()=>deleteGroupCompletely(group))
    );
    content.append(danger);
  }
  if (!isGroupOwner(group)) {
    content.append(groupActionButton("مغادرة المجموعة",()=>leaveGroup(group)));
  }
}
async function addGroupMember(group) {
  const raw=prompt("اكتب اسم المستخدم للشخص الذي تريد إضافته:");
  if (!raw) return;
  const username=normalizeUsername(raw);
  if (!validUsername(username)) return toast("اسم المستخدم غير صحيح.");
  try {
    const userSnap=await getDoc(doc(db,"usernames",username));
    if (!userSnap.exists()) return toast("لم نعثر على هذا المستخدم.");
    const uid=userSnap.data().uid;
    if (group.memberUids.includes(uid)) return toast("هذا المستخدم عضو بالفعل.");
    await updateDoc(doc(db,"groups",group.id),{memberUids:arrayUnion(uid),updatedAt:serverTimestamp()});
    toast("تمت إضافة العضو.");
  } catch(e) { console.error(e); toast("تعذرت إضافة العضو. تحقق من صلاحيات Firestore."); }
}
async function removeGroupMember(group, uid) {
  if (uid===group.creatorUid) return toast("لا يمكن طرد صاحب المجموعة.");
  if (!confirm("تريد إزالة هذا العضو من المجموعة؟")) return;
  try {
    const members=group.memberUids.filter(x=>x!==uid);
    const admins=(group.adminUids||[]).filter(x=>x!==uid);
    await updateDoc(doc(db,"groups",group.id),{memberUids:members,adminUids:admins,updatedAt:serverTimestamp()});
    toast("تمت إزالة العضو.");
    openGroupManagement({...group,memberUids:members,adminUids:admins});
  } catch(e) { console.error(e); toast("تعذرت إزالة العضو. تحقق من القواعد."); }
}
async function toggleGroupAdmin(group, uid, promote) {
  if (!isGroupOwner(group) || uid===group.creatorUid) return;
  const admins=new Set(group.adminUids||[]);
  promote ? admins.add(uid) : admins.delete(uid);
  try {
    await updateDoc(doc(db,"groups",group.id),{adminUids:[...admins]});
    toast(promote?"تم تعيينه مشرفاً.":"تم إلغاء صلاحيات المشرف.");
    openGroupManagement({...group,adminUids:[...admins]});
  } catch(e) { console.error(e); toast("تعذر تحديث صلاحيات المشرف."); }
}
async function renameGroup(group) {
  const name=prompt("اكتب الاسم الجديد للمجموعة:",group.name||"");
  if (!name?.trim()) return;
  const clean=name.trim();
  if (clean.length>50) return toast("اسم المجموعة طويل جداً.");
  try {
    await updateDoc(doc(db,"groups",group.id),{name:clean,updatedAt:serverTimestamp()});
    toast("تم تحديث اسم المجموعة.");
    const fresh={...group,name:clean};
    if (activeGroup?.id===group.id) { activeGroup=fresh; $("chatName").textContent=clean; }
    openGroupManagement(fresh);
  } catch(e) { console.error(e); toast("تعذر تعديل اسم المجموعة."); }
}
async function leaveGroup(group) {
  if (isGroupOwner(group)) return toast("انقل الملكية إلى مشرف آخر قبل مغادرة المجموعة.");
  if (!confirm("تريد مغادرة هذه المجموعة؟")) return;
  try {
    const members=group.memberUids.filter(x=>x!==currentUser.uid);
    const admins=(group.adminUids||[]).filter(x=>x!==currentUser.uid);
    await updateDoc(doc(db,"groups",group.id),{memberUids:members,adminUids:admins,updatedAt:serverTimestamp()});
    hide($("modalOverlay"));
    if (activeGroup?.id===group.id) $("backButton").click();
    toast("غادرت المجموعة.");
  } catch(e) { console.error(e); toast("تعذرت مغادرة المجموعة."); }
}
async function transferGroupOwnership(group) {
  const candidates=(group.memberUids||[]).filter(uid=>uid!==currentUser.uid);
  if (!candidates.length) return toast("لا يوجد عضو آخر لنقل الملكية إليه.");
  const raw=prompt("اكتب يوزر العضو الذي تريد نقل الملكية إليه:");
  if (!raw) return;
  try {
    const snap=await getDoc(doc(db,"usernames",normalizeUsername(raw)));
    if (!snap.exists() || !candidates.includes(snap.data().uid)) return toast("يجب اختيار عضو حالي بالمجموعة.");
    const newOwner=snap.data().uid;
    const admins=new Set(group.adminUids||[]); admins.add(newOwner);
    await updateDoc(doc(db,"groups",group.id),{creatorUid:newOwner,adminUids:[...admins],updatedAt:serverTimestamp()});
    toast("تم نقل ملكية المجموعة.");
    hide($("modalOverlay"));
  } catch(e) { console.error(e); toast("تعذر نقل الملكية."); }
}
async function deleteGroupCompletely(group) {
  if (!isGroupOwner(group)) return toast("حذف المجموعة لصاحبها فقط.");
  if (!confirm("حذف المجموعة نهائياً؟ سيتم حذف رسائلها أيضاً.")) return;
  try {
    const messages=await getDocs(collection(db,"groups",group.id,"messages"));
    for (let i=0;i<messages.docs.length;i+=400) {
      const batch=writeBatch(db);
      messages.docs.slice(i,i+400).forEach(d=>batch.delete(d.ref));
      await batch.commit();
    }
    const invite=group.inviteCode || group.id;
    await deleteDoc(doc(db,"inviteCodes",invite)).catch(()=>{});
    await deleteDoc(doc(db,"groups",group.id));
    hide($("modalOverlay"));
    if (activeGroup?.id===group.id) $("backButton").click();
    toast("تم حذف المجموعة ورسائلها.");
  } catch(e) { console.error(e); toast("تعذر حذف المجموعة. تحقق من صلاحيات Firestore."); }
}

function openGroup(group) {
  if (!currentUser || !group?.id) return;

  activeGroup = group;
  activeConversation = null;
  activeContact = null;

  $("chatName").textContent = safeText(group.name || "مجموعة");
  $("chatUsername").textContent =
    `${Array.isArray(group.memberUids) ? group.memberUids.length : 0} أعضاء`;
  $("chatAvatar").textContent =
    safeText(group.name || "م").trim().charAt(0) || "م";
  const tools = $("chatTools");
  if (tools && !$("manageActiveGroupButton")) {
    const manage = document.createElement("button");
    manage.id = "manageActiveGroupButton";
    manage.type = "button";
    manage.className = "secondary-button";
    manage.textContent = "إدارة المجموعة";
    manage.addEventListener("click", () => openGroupManagement(activeGroup));
    tools.append(manage);
  }
  if ($("manageActiveGroupButton")) $("manageActiveGroupButton").classList.toggle("hidden", !isGroupAdmin(group));

  hide($("mainView"));
  show($("chatView"));
  refreshChatTools();
  applyChatBackground();
  startMessageListener();
}

$("createGroupButton").addEventListener("click", () => {
  showGroupForm("create");
});

$("joinGroupButton").addEventListener("click", () => {
  showGroupForm("join");
});

/* Modal */

$("closeModalButton").addEventListener("click", () => {
  hide($("modalOverlay"));
});

$("modalOverlay").addEventListener("click", event => {
  if (event.target === $("modalOverlay")) {
    hide($("modalOverlay"));
  }
});

/* Initial mode */

setAuthMode(false);
