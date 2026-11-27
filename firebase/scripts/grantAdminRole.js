/**
 * Secure Admin Provisioning Script (run ONLY from a trusted backend environment).
 * Usage:
 *   GOOGLE_APPLICATION_CREDENTIALS=/path/to/serviceAccountKey.json node grantAdminRole.js <USER_UID>
 */
const admin = require("firebase-admin");

const uid = process.argv[2];
if (!uid) {
  console.error("Usage: node grantAdminRole.js <USER_UID>");
  process.exit(1);
}

admin.initializeApp({
  credential: admin.credential.applicationDefault()
});

(async () => {
  await admin.auth().setCustomUserClaims(uid, { admin: true, role: "admin" });
  await admin.firestore().collection("users").doc(uid).set(
    { role: "admin", accountStatus: "active" },
    { merge: true }
  );
  console.log(`Granted admin custom claim and Firestore admin role to UID: ${uid}`);
  process.exit(0);
})();
