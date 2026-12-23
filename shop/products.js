/*
  ============================================================
  SHOP SETTINGS AND PRODUCTS — this is the only file you need to edit.
  ຕັ້ງຄ່າຮ້ານ ແລະ ລາຍການສິນຄ້າ — ແກ້ໄຂແຕ່ໄຟລ໌ນີ້ໄຟລ໌ດຽວ.
  ============================================================

  HOW TO CHANGE A PRICE / ວິທີປ່ຽນລາຄາ
    Find the product below and change the number after  price:
    ຊອກຫາສິນຄ້າຂ້າງລຸ່ມ ແລ້ວປ່ຽນຕົວເລກຫຼັງ  price:

      price: 219000,    ← write the number only, no commas, no ₭
                          ຂຽນແຕ່ຕົວເລກ ບໍ່ຕ້ອງໃສ່ຈຸດ ຫຼື ₭
      price: null,      ← price not decided yet: the site shows "Ask for price"
                          ຍັງບໍ່ມີລາຄາ: ໜ້າເວັບຈະສະແດງ "ສອບຖາມລາຄາ"

  HOW TO ADD A PRODUCT / ວິທີເພີ່ມສິນຄ້າ
    Copy one whole product block, from {  to  },  and paste it below the last one.
    Give it a new id (letters, numbers and - only) and change the text.
    ສຳເນົາທັງບລັອກ ຕັ້ງແຕ່ {  ຫາ  },  ແລ້ວວາງຕໍ່ທ້າຍ. ຕັ້ງ id ໃໝ່ ແລະ ປ່ຽນຂໍ້ຄວາມ.

  STOCK / ສະຕັອກ
      stock: 5,          ← pieces in the shop: shows "Ready to ship · 5 in stock"
                           ຈຳນວນທີ່ມີໃນຮ້ານ: ສະແດງ "ພ້ອມສົ່ງ · ເຫຼືອ 5 ລູກ"
      stock: "",         ← ready to ship, without showing a number / ພ້ອມສົ່ງ ບໍ່ສະແດງຈຳນວນ
      stock: 0,          ← none in the shop / ບໍ່ມີໃນຮ້ານ
      preorder: "7-15",  ← with stock 0: "Pre-order · 7-15 days"
                           ເມື່ອ stock ເປັນ 0: "ສັ່ງຈອງ · 7-15 ມື້"
      preorder: "",      ← with stock 0: "Sold out", customers cannot add it
                           ເມື່ອ stock ເປັນ 0: "ໝົດແລ້ວ" ລູກຄ້າເພີ່ມໃສ່ກະຕ່າບໍ່ໄດ້

  EASIER: USE A GOOGLE SHEET / ງ່າຍກວ່າ: ໃຊ້ Google Sheet
    Put the published CSV link of your stock sheet in  sheetCsvUrl  below.
    Then you change price and stock in the sheet on your phone, and the site
    follows within a few minutes. Values in the sheet win over this file.
    ໃສ່ລິ້ງ CSV ຂອງ Google Sheet ໃນ sheetCsvUrl ລຸ່ມນີ້. ຫຼັງຈາກນັ້ນ ປ່ຽນລາຄາ
    ແລະ ສະຕັອກໃນ Sheet ໄດ້ຈາກໂທລະສັບ ເວັບຈະອັບເດດພາຍໃນບໍ່ເທົ່າໃດນາທີ.

  HOW TO HIDE A PRODUCT (sold out) / ວິທີເຊື່ອງສິນຄ້າ (ໝົດ)
    Add   hidden: true,   inside its block.  /  ເພີ່ມ   hidden: true,   ໃນບລັອກ.

  PHOTO (optional) / ຮູບ (ບໍ່ບັງຄັບ)
    Upload a photo into the  shop/images  folder, then add for example
      photo: "images/swift-block.jpg",
    Without a photo the site shows a drawn cube in the colours under  faces:
    ( W white, Y yellow, R red, O orange, B blue, G green )

  Keep the quotes "  " and the commas ,  as they are.
  ຮັກສາເຄື່ອງໝາຍ "  " ແລະ ,  ໄວ້ຄືເກົ່າ.
*/

window.SHOPDATA = {

  shop: {
    name: { en: "Not_mejame", lo: "Not_mejame" },
    whatsapp: "8562096634557",                    // digits only, starting with 856
    phoneDisplay: "+856 20 96 634 557",
    tiktok: "",                                   // e.g. "@yourshop"
    sheetCsvUrl: "https://docs.google.com/spreadsheets/d/e/2PACX-1vTWRdLSP26a4JNc5UdzLmFEctf9T3sX70deCBiQppqL2nNW5WujOTqmrPy1nwmPaYD_BmnVaaN0KrTk/pub?gid=443625712&single=true&output=csv",                              // Google Sheet "Publish to web" CSV link (optional)
    couriers: [
      { id: "HAL", en: "HAL Express",      lo: "HAL" },
      { id: "ANS", en: "Anousith Express", lo: "ອານຸສິດ" }
    ]
  },

  products: [
    {
      id: "swift-block-3x3",
      glow: "#ff6a1a",      // colour of the light behind this cube
      photo: "images/swift-block-3x3-v3.jpg",
      price: 219000,
      stock: 0,              // in transit from China (see the Website tab in the Google Sheet)
      preorder: "7-15",
      faces: ["W", "R", "G"],
      en: { name: "Swift Block 355S",
            desc: "Magnetic 3×3 that turns smoothly and easily. A great first speed cube for beginners and kids." },
      lo: { name: "Swift Block 355S",
            desc: "ຣູບິກ 3×3 ແມ່ເຫຼັກ ໝຸນລື່ນ ແລະ ງ່າຍ. ເໝາະເປັນຣູບິກສະປີດລູກທຳອິດ ສຳລັບມືໃໝ່ ແລະ ເດັກນ້ອຍ." }
    },
    {
      id: "gan-356-me",
      glow: "#1f7bff",      // colour of the light behind this cube
      photo: "images/gan-356-me-v3.jpg",
      price: 449000,
      stock: 0,              // in transit from China
      preorder: "7-15",
      faces: ["W", "R", "B"],
      tag: "pro",
      en: { name: "GAN 356 ME 3×3",
            desc: "Magnetic competition-grade speed cube from GAN. Fast, stable and built for racing." },
      lo: { name: "GAN 356 ME 3×3",
            desc: "ຣູບິກສະປີດແມ່ເຫຼັກ ລະດັບແຂ່ງຂັນ ຈາກ GAN. ໄວ ໝັ້ນຄົງ ເໝາະສຳລັບການແຂ່ງ." }
    },
    {
      id: "swift-block-super-maglev",
      glow: "#8b3dff",      // colour of the light behind this cube
      photo: "images/swift-block-super-maglev-v3.jpg",
      price: 499000,
      stock: 0,              // ordered, not arrived yet
      preorder: "7-15",
      faces: ["Y", "G", "O"],
      tag: "new",
      en: { name: "Swift Block 3×3 Super Maglev",
            desc: "Magnetic levitation (maglev) speed cube for an extra-light, smooth racing feel." },
      lo: { name: "Swift Block 3×3 Super Maglev",
            desc: "ຣູບິກສະປີດລະບົບແມ່ເຫຼັກລອຍ (Maglev) ໝຸນເບົາ ແລະ ລື່ນເປັນພິເສດ ສຳລັບການແຂ່ງ." }
    },
    {
      id: "gan-v100-maglev-uv",
      glow: "#12b8b0",      // colour of the light behind this cube
      photo: "images/gan-v100-v3.jpg",
      price: 799000,
      stock: 0,
      preorder: "7-15",
      faces: ["W", "R", "B"],
      tag: "new",
      en: { name: "GAN V100 Maglev UV",
            desc: "GAN's V100 3×3 speed cube with magnetic levitation (maglev), UV version." },
      lo: { name: "GAN V100 Maglev UV",
            desc: "ຣູບິກສະປີດ 3×3 ລຸ້ນ V100 ຈາກ GAN ລະບົບແມ່ເຫຼັກລອຍ (Maglev) ລຸ້ນ UV." }
    }
  ]
};
