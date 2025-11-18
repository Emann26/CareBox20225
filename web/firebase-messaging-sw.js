// ✅ firebase-messaging-sw.js
// This file enables background push notifications for Flutter Web (Firebase Cloud Messaging)

importScripts('https://www.gstatic.com/firebasejs/10.12.3/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.12.3/firebase-messaging-compat.js');

// ✅ Initialize Firebase using your web config
firebase.initializeApp({
  apiKey: "AIzaSyCaT4sRjVhMhmBNmRexgIBUu4EF-toOUKQ",
  appId: "1:398238886315:web:3195c85d5369c83fbb4aee",
  messagingSenderId: "398238886315",
  projectId: "careboxfinal",
  authDomain: "careboxfinal.firebaseapp.com",
  storageBucket: "careboxfinal.firebasestorage.app",
  measurementId: "G-20VQPY72NR",
});

// ✅ Initialize Firebase Messaging
const messaging = firebase.messaging();

// ✅ Handle background messages
messaging.onBackgroundMessage(function (payload) {
  console.log('[firebase-messaging-sw.js] Received background message ', payload);

  const notificationTitle = payload.notification?.title || 'CareBox Notification';
  const notificationOptions = {
    body: payload.notification?.body || 'You have a new update.',
    icon: '/icons/Icon-192.png', // Optional: adjust if you have a custom icon
  };

  self.registration.showNotification(notificationTitle, notificationOptions);
});
