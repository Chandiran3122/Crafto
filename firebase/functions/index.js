const { onCall, HttpsError } = require("firebase-functions/v2/https");
const admin = require("firebase-admin");

admin.initializeApp();
const db = admin.firestore();

async function assertActiveAdmin(request) {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Authentication is required.");
  }
  if (!request.auth.token.email_verified) {
    throw new HttpsError("permission-denied", "Email verification is required.");
  }

  const uid = request.auth.uid;
  const userSnap = await db.collection("users").doc(uid).get();
  const userData = userSnap.exists ? userSnap.data() : null;
  const hasClaim = request.auth.token.admin === true || request.auth.token.role === "admin";
  const isDocAdmin = userData && userData.role === "admin";
  const isActive = !userData || userData.accountStatus === "active";

  if ((!hasClaim && !isDocAdmin) || !isActive) {
    throw new HttpsError("permission-denied", "Active administrator privileges are required.");
  }
  return { uid, email: request.auth.token.email || "" };
}

exports.setUserAccountStatus = onCall(async (request) => {
  const actor = await assertActiveAdmin(request);
  const { targetUserId, accountStatus } = request.data || {};

  if (!targetUserId || typeof targetUserId !== "string") {
    throw new HttpsError("invalid-argument", "targetUserId is required.");
  }
  if (accountStatus !== "active" && accountStatus !== "inactive") {
    throw new HttpsError("invalid-argument", "accountStatus must be 'active' or 'inactive'.");
  }
  if (targetUserId === actor.uid) {
    throw new HttpsError("failed-precondition", "Administrators cannot deactivate their own account.");
  }

  const disabled = accountStatus === "inactive";
  await admin.auth().updateUser(targetUserId, { disabled });
  if (disabled) {
    await admin.auth().revokeRefreshTokens(targetUserId);
  }

  await db.collection("users").doc(targetUserId).set(
    { accountStatus },
    { merge: true }
  );

  await db.collection("activityLogs").add({
    action: disabled ? "DEACTIVATE_USER" : "ACTIVATE_USER",
    performedBy: actor.uid,
    performedByEmail: actor.email,
    affectedUserId: targetUserId,
    timestamp: admin.firestore.FieldValue.serverTimestamp(),
    details: `Set accountStatus to ${accountStatus}`
  });

  return { success: true, targetUserId, accountStatus };
});

exports.deleteUserAccount = onCall(async (request) => {
  const actor = await assertActiveAdmin(request);
  const { targetUserId } = request.data || {};

  if (!targetUserId || typeof targetUserId !== "string") {
    throw new HttpsError("invalid-argument", "targetUserId is required.");
  }
  if (targetUserId === actor.uid) {
    throw new HttpsError("failed-precondition", "Administrators cannot delete their own account.");
  }

  await admin.auth().deleteUser(targetUserId);
  await db.collection("users").doc(targetUserId).delete();

  // Delete user's owned supply documents in batches
  const suppliesSnap = await db.collection("supplies").where("ownerUserId", "==", targetUserId).get();
  const batch = db.batch();
  suppliesSnap.docs.forEach((doc) => batch.delete(doc.ref));
  await batch.commit();

  await db.collection("activityLogs").add({
    action: "DELETE_USER",
    performedBy: actor.uid,
    performedByEmail: actor.email,
    affectedUserId: targetUserId,
    timestamp: admin.firestore.FieldValue.serverTimestamp(),
    details: `Deleted Auth account, user profile, and ${suppliesSnap.size} supplies`
  });

  return { success: true, targetUserId, deletedSupplies: suppliesSnap.size };
});
