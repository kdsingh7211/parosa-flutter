// Import the Firebase scripts
importScripts("https://www.gstatic.com/firebasejs/9.23.0/firebase-app-compat.js");
importScripts("https://www.gstatic.com/firebasejs/9.23.0/firebase-messaging-compat.js");

// Your web app's Firebase configuration
const firebaseConfig = {
  apiKey: "AIzaSyCH7rMevkIeTQDxZQsgYIGThPNe5GOQIl4",
  authDomain: "parosa-84031.firebaseapp.com",
  projectId: "parosa-84031",
  storageBucket: "parosa-84031.firebasestorage.app",
  messagingSenderId: "49408279351",
  appId: "1:49408279351:web:d0d72f17e583fcd18010b2"
};

// Initialize Firebase
firebase.initializeApp(firebaseConfig);

// Retrieve an instance of Firebase Messaging
const messaging = firebase.messaging();