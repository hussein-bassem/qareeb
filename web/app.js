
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
  onSnapshot,
  getDocs,
  addDoc,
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

let favorites = new Set(
  JSON.parse(localStorage.getItem("qareeb_favorites") || "[]")
);

let archived = new Set(
  JSON.parse(localStorage.getItem("qareeb_archived") || "[]")
);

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

    return;
  }

  try {
    await loadProfile(user);
    await updateInterface();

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

    $("chatName").textContent =
      profile.displayName || "مستخدم QAREEB";

    $("chatUsername").textContent =
      "@" + safeText(profile.username);

    $("chatAvatar").textContent =
      safeText(profile.displayName || "Q").charAt(0);

    hide($("mainView"));
    show($("chatView"));

    startMessageListener();

  } catch (error) {
    console.error(error);
    toast("تعذر فتح المحادثة. تحقق من صلاحيات Firestore.");
  }
}

/* Messages listener */

function startMessageListener() {
  if (unsubscribeMessages) unsubscribeMessages();

  const messagesRef = activeGroup
    ? collection(db, "groups", activeGroup.id, "messages")
    : collection(db, "conversations", activeConversation, "messages");

  const messagesQuery = query(
    messagesRef,
    orderBy("createdAt", "asc")
  );

  unsubscribeMessages = onSnapshot(
    messagesQuery,
    snapshot => {
      const container = $("messages");
      container.replaceChildren();

      if (snapshot.empty) {
        const empty = document.createElement("div");
        empty.className = "empty-state";
        empty.textContent = "ابدأ المحادثة برسالة جديدة.";
        container.append(empty);
        return;
      }

      snapshot.forEach(messageDoc => {
        renderMessage(messageDoc.data());
      });

      container.scrollTop = container.scrollHeight;
    },
    error => {
      console.error(error);
      toast("تعذر تحميل الرسائل. تحقق من قواعد Firestore.");
    }
  );
}

/* Render message */

function renderMessage(message) {
  const container = $("messages");

  const mine = message.senderUid === currentUser.uid;

  const bubble = document.createElement("div");

  bubble.style.maxWidth = "82%";
  bubble.style.width = "fit-content";
  bubble.style.padding = "11px 14px";
  bubble.style.borderRadius = "17px";
  bubble.style.marginInlineStart = mine ? "auto" : "0";
  bubble.style.marginInlineEnd = mine ? "0" : "auto";
  bubble.style.background = mine
    ? "linear-gradient(135deg,#7046ce,#9b78f2)"
    : "#261c36";

  const text = document.createElement("div");
  text.textContent = safeText(message.text);
  text.style.whiteSpace = "pre-wrap";
  text.style.overflowWrap = "anywhere";

  const time = document.createElement("small");
  time.textContent = formatTime(message.createdAt);
  time.style.display = "block";
  time.style.opacity = ".7";
  time.style.fontSize = "10px";
  time.style.marginTop = "4px";

  bubble.append(text, time);
  container.append(bubble);
}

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
      senderUsername: currentProfile.username || "",
      text,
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

  } catch (error) {
    console.error(error);
    toast("تعذر إرسال الرسالة. تحقق من قواعد Firestore.");
  } finally {
    $("sendButton").disabled = false;
  }
});

/* Back from chat */

$("backButton").addEventListener("click", () => {
  if (unsubscribeMessages) {
    unsubscribeMessages();
    unsubscribeMessages = null;
  }

  activeConversation = null;
  activeContact = null;
  activeGroup = null;

  hide($("chatView"));
  show($("mainView"));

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

  const avatar = document.createElement("span");
  avatar.textContent =
    safeText(profile.displayName || "Q").charAt(0);

  const details = document.createElement("div");
  details.style.flex = "1";

  const name = document.createElement("strong");
  name.textContent = safeText(profile.displayName);

  const last = document.createElement("small");
  last.textContent = safeText(chat.lastMessage || "ابدأ المحادثة");

  details.append(name, last);

  const open = document.createElement("button");
  open.className = "primary-button";
  open.textContent = "فتح";
  open.addEventListener("click", event => {
    event.stopPropagation();
    openChat(profile);
  });

  card.append(avatar, details, open);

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

  if (favorites.has(activeConversation)) {
    favorites.delete(activeConversation);
    toast("تمت الإزالة من المفضلة.");
  } else {
    favorites.add(activeConversation);
    toast("تمت الإضافة إلى المفضلة.");
  }

  saveLocalSets();
  renderChats();
}

async function toggleCurrentArchive() {
  if (!activeConversation) return;

  if (archived.has(activeConversation)) {
    archived.delete(activeConversation);
    toast("تم إلغاء الأرشفة.");
  } else {
    archived.add(activeConversation);
    toast("تمت أرشفة المحادثة.");
  }

  saveLocalSets();
  renderChats();
}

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

    actions.append(copyCode, open);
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

  hide($("mainView"));
  show($("chatView"));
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
