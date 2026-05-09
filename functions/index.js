const functions = require("firebase-functions");
const admin = require("firebase-admin");
admin.initializeApp();

exports.sendPriceUpdateNotification = functions.https.onCall(async (data, context) => {
  const variantIds = data.variantIds;

  if (!variantIds || variantIds.length === 0) {
    throw new functions.https.HttpsError(
        "invalid-argument",
        "The function must be called with a list of variantIds.",
    );
  }

  // 1. Find all variants that were updated to get their names
  const variantDocs = await admin.firestore().collection("variants")
      .where(admin.firestore.FieldPath.documentId(), "in", variantIds)
      .get();

  const variantsById = {};
  variantDocs.forEach((doc) => {
    variantsById[doc.id] = doc.data();
  });

  // 2. Find distributors who can see ANY of the updated variants
  const distributorsSnapshot = await admin.firestore()
      .collection("distributors")
      .where("visibleVariantIds", "array-contains-any", variantIds)
      .get();

  const notifications = [];

  // 3. Create notifications for each relevant distributor
  distributorsSnapshot.forEach((distributorDoc) => {
    const distributorData = distributorDoc.data();
    const token = distributorData.fcmToken;
    const visibleIds = distributorData.visibleVariantIds;

    if (token) {
      const relevantVariantIds = variantIds
          .filter((id) => visibleIds.includes(id));

      relevantVariantIds.forEach((variantId) => {
        const variant = variantsById[variantId];
        if (variant) {
          const payload = {
            notification: {
              title: "Price Update",
              body: `${variant.productName} - ${variant.name}`,
            },
            token: token,
          };
          notifications.push(admin.messaging().send(payload));
        }
      });
    }
  });

  // 4. Send all notifications
  await Promise.all(notifications);

  return {
    success: true,
    message: `Notifications sent to ${distributorsSnapshot.size} distributors.`,
  };
});