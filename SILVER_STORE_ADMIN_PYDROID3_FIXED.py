# -*- coding: utf-8 -*-
"""
𝐒𝐈𝐋𝐕𝐄𝐑 𝐒𝐓𝐎𝐑𝐄 — FULL ADMIN EDITION
Pydroid 3 / python-telegram-bot 22.x

Features:
- Telegram Stars automatic payments (XTR)
- Automatic points top-up
- Digital product delivery after payment
- Full admin panel
- Add/edit/delete products
- Add/delete top-up packages
- User search
- Add/deduct points
- Ban/unban users
- Broadcast
- Store on/off
- Statistics
- Recent orders
- Persistent SQLite database

Put your NEW token in BOT_TOKEN below.
"""

import sqlite3
import logging
import asyncio
from telegram import Update, InlineKeyboardButton, InlineKeyboardMarkup, LabeledPrice
from telegram.ext import (
    Application, CommandHandler, CallbackQueryHandler, MessageHandler,
    PreCheckoutQueryHandler, ContextTypes, ConversationHandler, filters
)

# =========================================================
# 🔑 Pydroid 3: PUT YOUR NEW BOT TOKEN HERE
# =========================================================
BOT_TOKEN = "ضع_توكن_البوت_الجديد_هنا"

# 👑 OWNER / ADMIN ID
ADMIN_ID = 6067812024

DB_FILE = "silver_store.db"

# Conversation states
P_NAME, P_DESC, P_PRICE, P_DELIVERY = range(4)
PK_NAME, PK_STARS, PK_POINTS = range(10, 13)
U_ID, U_AMOUNT = range(20, 22)
SEARCH_ID = 30
BROADCAST = 40
EDIT_SELECT, EDIT_FIELD, EDIT_VALUE = range(50, 53)

logging.basicConfig(
    format="%(asctime)s - %(name)s - %(levelname)s - %(message)s",
    level=logging.INFO
)
logger = logging.getLogger("SILVER")


# =========================================================
# DATABASE
# =========================================================

def conn():
    c = sqlite3.connect(DB_FILE)
    c.row_factory = sqlite3.Row
    return c


def init_db():
    c = conn()

    c.execute("""
    CREATE TABLE IF NOT EXISTS users(
        user_id INTEGER PRIMARY KEY,
        username TEXT DEFAULT '',
        first_name TEXT DEFAULT '',
        points INTEGER DEFAULT 0,
        banned INTEGER DEFAULT 0,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    )""")

    c.execute("""
    CREATE TABLE IF NOT EXISTS products(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        description TEXT DEFAULT '',
        price INTEGER NOT NULL,
        delivery TEXT NOT NULL,
        active INTEGER DEFAULT 1,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    )""")

    c.execute("""
    CREATE TABLE IF NOT EXISTS packages(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        stars INTEGER NOT NULL,
        points INTEGER NOT NULL,
        active INTEGER DEFAULT 1
    )""")

    c.execute("""
    CREATE TABLE IF NOT EXISTS orders(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        stars INTEGER NOT NULL,
        charge_id TEXT,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    )""")

    c.execute("""
    CREATE TABLE IF NOT EXISTS topups(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        package_id INTEGER NOT NULL,
        stars INTEGER NOT NULL,
        points INTEGER NOT NULL,
        charge_id TEXT UNIQUE,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    )""")

    c.execute("""
    CREATE TABLE IF NOT EXISTS settings(
        key TEXT PRIMARY KEY,
        value TEXT DEFAULT ''
    )""")

    c.execute("""
    INSERT OR IGNORE INTO settings(key,value)
    VALUES('store_enabled','1')
    """)

    if c.execute("SELECT COUNT(*) FROM packages").fetchone()[0] == 0:
        c.executemany(
            "INSERT INTO packages(name,stars,points) VALUES(?,?,?)",
            [
                ("الباقة البرونزية", 100, 100),
                ("الباقة الفضية", 250, 250),
                ("الباقة الذهبية", 500, 500),
                ("الباقة الماسية", 1000, 1000),
            ]
        )

    c.commit()
    c.close()


def ensure_user(u):
    c = conn()
    c.execute("""
    INSERT INTO users(user_id,username,first_name)
    VALUES(?,?,?)
    ON CONFLICT(user_id) DO UPDATE SET
      username=excluded.username,
      first_name=excluded.first_name
    """, (u.id, u.username or "", u.first_name or ""))
    c.commit()
    c.close()


def setting(key, default=""):
    c = conn()
    r = c.execute("SELECT value FROM settings WHERE key=?", (key,)).fetchone()
    c.close()
    return r["value"] if r else default


def set_setting(key, value):
    c = conn()
    c.execute("""
    INSERT INTO settings(key,value) VALUES(?,?)
    ON CONFLICT(key) DO UPDATE SET value=excluded.value
    """, (key, value))
    c.commit()
    c.close()


def banned(uid):
    c = conn()
    r = c.execute("SELECT banned FROM users WHERE user_id=?", (uid,)).fetchone()
    c.close()
    return bool(r and r["banned"])


def points(uid):
    c = conn()
    r = c.execute("SELECT points FROM users WHERE user_id=?", (uid,)).fetchone()
    c.close()
    return int(r["points"]) if r else 0


def change_points(uid, amount):
    c = conn()
    c.execute(
        "INSERT INTO users(user_id,points) VALUES(?,?) "
        "ON CONFLICT(user_id) DO UPDATE SET points=points+?",
        (uid, amount, amount)
    )
    c.commit()
    r = c.execute("SELECT points FROM users WHERE user_id=?", (uid,)).fetchone()
    c.close()
    return max(0, int(r["points"]))


def set_ban(uid, value):
    c = conn()
    c.execute(
        "INSERT INTO users(user_id,banned) VALUES(?,?) "
        "ON CONFLICT(user_id) DO UPDATE SET banned=?",
        (uid, int(value), int(value))
    )
    c.commit()
    c.close()


def products():
    c = conn()
    r = c.execute("SELECT * FROM products WHERE active=1 ORDER BY id DESC").fetchall()
    c.close()
    return r


def product(pid):
    c = conn()
    r = c.execute("SELECT * FROM products WHERE id=? AND active=1", (pid,)).fetchone()
    c.close()
    return r


def product_any(pid):
    c = conn()
    r = c.execute("SELECT * FROM products WHERE id=?", (pid,)).fetchone()
    c.close()
    return r


def add_product(name, desc, price, delivery):
    c = conn()
    cur = c.execute(
        "INSERT INTO products(name,description,price,delivery) VALUES(?,?,?,?)",
        (name, desc, price, delivery)
    )
    c.commit()
    pid = cur.lastrowid
    c.close()
    return pid


def update_product(pid, field, value):
    allowed = {"name", "description", "price", "delivery"}
    if field not in allowed:
        return False
    c = conn()
    c.execute(f"UPDATE products SET {field}=? WHERE id=?", (value, pid))
    c.commit()
    ok = c.total_changes > 0
    c.close()
    return ok


def delete_product(pid):
    c = conn()
    c.execute("UPDATE products SET active=0 WHERE id=?", (pid,))
    ok = c.total_changes > 0
    c.commit()
    c.close()
    return ok


def packages():
    c = conn()
    r = c.execute("SELECT * FROM packages WHERE active=1 ORDER BY stars").fetchall()
    c.close()
    return r


def package(pid):
    c = conn()
    r = c.execute("SELECT * FROM packages WHERE id=? AND active=1", (pid,)).fetchone()
    c.close()
    return r


def add_package(name, stars, pts):
    c = conn()
    cur = c.execute(
        "INSERT INTO packages(name,stars,points) VALUES(?,?,?)",
        (name, stars, pts)
    )
    c.commit()
    pid = cur.lastrowid
    c.close()
    return pid


def delete_package(pid):
    c = conn()
    c.execute("UPDATE packages SET active=0 WHERE id=?", (pid,))
    ok = c.total_changes > 0
    c.commit()
    c.close()
    return ok


def save_order(uid, pid, stars, charge):
    c = conn()
    c.execute(
        "INSERT INTO orders(user_id,product_id,stars,charge_id) VALUES(?,?,?,?)",
        (uid, pid, stars, charge)
    )
    c.commit()
    c.close()


def save_topup(uid, pid, stars, pts, charge):
    c = conn()
    try:
        c.execute(
            "INSERT INTO topups(user_id,package_id,stars,points,charge_id) VALUES(?,?,?,?,?)",
            (uid, pid, stars, pts, charge)
        )
        c.commit()
        ok = True
    except sqlite3.IntegrityError:
        ok = False
    c.close()
    return ok


# =========================================================
# KEYBOARDS
# =========================================================

def main_kb(user_id=None):
    rows = [
        [
            InlineKeyboardButton("🛍 المتجر", callback_data="shop"),
            InlineKeyboardButton("💎 شحن النقاط", callback_data="topup")
        ],
        [
            InlineKeyboardButton("💰 رصيدي", callback_data="balance"),
            InlineKeyboardButton("📦 المنتجات", callback_data="products")
        ],
        [
            InlineKeyboardButton("ℹ️ معلومات", callback_data="about"),
            InlineKeyboardButton("🆘 الدعم", callback_data="support")
        ]
    ]
    # يظهر زر الإدارة فقط للحساب الذي رقمه مطابق لـ ADMIN_ID
    if user_id == ADMIN_ID:
        rows.insert(0, [InlineKeyboardButton("👑 لوحة الإدارة", callback_data="admin")])
    return InlineKeyboardMarkup(rows)


def admin_kb():
    return InlineKeyboardMarkup([
        [InlineKeyboardButton("📊 الإحصائيات", callback_data="ad_stats"),
         InlineKeyboardButton("👥 المستخدمون", callback_data="ad_users")],
        [InlineKeyboardButton("📦 المنتجات", callback_data="ad_products"),
         InlineKeyboardButton("➕ إضافة منتج", callback_data="ad_add_product")],
        [InlineKeyboardButton("✏️ تعديل منتج", callback_data="ad_edit_product"),
         InlineKeyboardButton("🗑 حذف منتج", callback_data="ad_delete_product")],
        [InlineKeyboardButton("💎 باقات الشحن", callback_data="ad_packages"),
         InlineKeyboardButton("➕ إضافة باقة", callback_data="ad_add_package")],
        [InlineKeyboardButton("🗑 حذف باقة", callback_data="ad_delete_package")],
        [InlineKeyboardButton("💰 تعديل نقاط", callback_data="ad_points"),
         InlineKeyboardButton("🔎 بحث مستخدم", callback_data="ad_search")],
        [InlineKeyboardButton("🚫 حظر/فك حظر", callback_data="ad_ban")],
        [InlineKeyboardButton("📢 إذاعة", callback_data="ad_broadcast")],
        [InlineKeyboardButton("🧾 آخر الطلبات", callback_data="ad_orders")],
        [InlineKeyboardButton("⚙️ إعدادات المتجر", callback_data="ad_settings")],
        [InlineKeyboardButton("🏠 الرئيسية", callback_data="home")]
    ])


def back_admin():
    return InlineKeyboardMarkup([
        [InlineKeyboardButton("↩️ لوحة الإدارة", callback_data="admin")]
    ])


# =========================================================
# USER
# =========================================================

async def start(update, context):
    ensure_user(update.effective_user)
    if banned(update.effective_user.id):
        await update.message.reply_text("🚫 تم حظرك من استخدام البوت.")
        return

    if setting("store_enabled", "1") != "1":
        await update.message.reply_text(
            "🔒 المتجر مغلق مؤقتاً من الإدارة."
        )
        return

    await update.message.reply_text(
        "✨ <b>𝐒𝐈𝐋𝐕𝐄𝐑 𝐒𝐓𝐎𝐑𝐄</b>\n\n"
        "مرحباً بك في متجرنا 💎\n"
        "⭐ دفع تلقائي\n"
        "💎 شحن نقاط تلقائي\n"
        "📦 تسليم المنتجات تلقائياً\n\n"
        "اختر من القائمة:",
        parse_mode="HTML",
        reply_markup=main_kb(update.effective_user.id)
    )


async def home(update, context):
    q = update.callback_query
    await q.answer()
    await q.edit_message_text(
        "✨ <b>𝐒𝐈𝐋𝐕𝐄𝐑 𝐒𝐓𝐎𝐑𝐄</b>\n\nاختر من القائمة:",
        parse_mode="HTML",
        reply_markup=main_kb(q.from_user.id)
    )


async def balance(update, context):
    q = update.callback_query
    await q.answer()
    ensure_user(q.from_user)
    await q.edit_message_text(
        f"💰 <b>رصيدك</b>\n\n💎 النقاط: <b>{points(q.from_user.id)}</b>",
        parse_mode="HTML",
        reply_markup=InlineKeyboardMarkup([
            [InlineKeyboardButton("💎 شحن", callback_data="topup")],
            [InlineKeyboardButton("🏠 الرئيسية", callback_data="home")]
        ])
    )


async def topup(update, context):
    q = update.callback_query
    await q.answer()
    ps = packages()
    if not ps:
        await q.edit_message_text("لا توجد باقات حالياً.", reply_markup=back_admin())
        return
    buttons = [[InlineKeyboardButton(
        f"💎 {p['name']} | ⭐ {p['stars']} → {p['points']} نقطة",
        callback_data=f"topup_buy:{p['id']}"
    )] for p in ps]
    buttons.append([InlineKeyboardButton("🏠 الرئيسية", callback_data="home")])
    await q.edit_message_text(
        "💎 <b>شحن النقاط</b>\n\nبعد نجاح الدفع تضاف النقاط تلقائياً.",
        parse_mode="HTML",
        reply_markup=InlineKeyboardMarkup(buttons)
    )


async def topup_buy(update, context):
    q = update.callback_query
    await q.answer()
    p = package(int(q.data.split(":")[1]))
    if not p:
        await q.answer("❌ الباقة غير متاحة.", show_alert=True)
        return
    await context.bot.send_invoice(
        chat_id=q.from_user.id,
        title=p["name"][:32],
        description=f"شحن {p['points']} نقطة"[:255],
        payload=f"topup:{p['id']}",
        currency="XTR",
        prices=[LabeledPrice(p["name"][:32], int(p["stars"]))],
        provider_token="",
        start_parameter=f"topup-{p['id']}"
    )


async def shop(update, context):
    q = update.callback_query
    await q.answer()
    ps = products()
    if not ps:
        await q.edit_message_text(
            "🛍️ لا توجد منتجات حالياً.",
            reply_markup=InlineKeyboardMarkup([
                [InlineKeyboardButton("🏠 الرئيسية", callback_data="home")]
            ])
        )
        return
    buttons = [[InlineKeyboardButton(
        f"🛒 {p['name']} — ⭐ {p['price']}",
        callback_data=f"view:{p['id']}"
    )] for p in ps]
    buttons.append([InlineKeyboardButton("🏠 الرئيسية", callback_data="home")])
    await q.edit_message_text(
        "🛍️ <b>المتجر</b>\n\nاختر المنتج:",
        parse_mode="HTML",
        reply_markup=InlineKeyboardMarkup(buttons)
    )


async def view_product(update, context):
    q = update.callback_query
    await q.answer()
    p = product(int(q.data.split(":")[1]))
    if not p:
        await q.edit_message_text("❌ المنتج غير متاح.", reply_markup=back_admin())
        return
    await q.edit_message_text(
        f"💎 <b>{p['name']}</b>\n\n"
        f"📝 {p['description'] or 'بدون وصف'}\n\n"
        f"⭐ السعر: <b>{p['price']}</b>",
        parse_mode="HTML",
        reply_markup=InlineKeyboardMarkup([
            [InlineKeyboardButton(
                f"💳 شراء — ⭐ {p['price']}",
                callback_data=f"buy:{p['id']}"
            )],
            [InlineKeyboardButton("↩️ المتجر", callback_data="shop")]
        ])
    )


async def buy(update, context):
    q = update.callback_query
    await q.answer()
    p = product(int(q.data.split(":")[1]))
    if not p:
        await q.answer("❌ المنتج غير متاح.", show_alert=True)
        return
    await context.bot.send_invoice(
        chat_id=q.from_user.id,
        title=p["name"][:32],
        description=(p["description"] or "منتج رقمي")[:255],
        payload=f"product:{p['id']}",
        currency="XTR",
        prices=[LabeledPrice(p["name"][:32], int(p["price"]))],
        provider_token="",
        start_parameter=f"product-{p['id']}"
    )


async def precheckout(update, context):
    q = update.pre_checkout_query
    try:
        kind, item_id = q.invoice_payload.split(":")
        item_id = int(item_id)
    except Exception:
        await q.answer(ok=False, error_message="طلب غير صالح.")
        return

    if kind == "product":
        p = product(item_id)
        if not p or int(q.total_amount) != int(p["price"]):
            await q.answer(ok=False, error_message="المنتج أو السعر غير صحيح.")
            return
    elif kind == "topup":
        p = package(item_id)
        if not p or int(q.total_amount) != int(p["stars"]):
            await q.answer(ok=False, error_message="الباقة أو السعر غير صحيح.")
            return
    else:
        await q.answer(ok=False, error_message="طلب غير معروف.")
        return

    await q.answer(ok=True)


async def successful_payment(update, context):
    u = update.effective_user
    ensure_user(u)
    pay = update.message.successful_payment

    try:
        kind, item_id = pay.invoice_payload.split(":")
        item_id = int(item_id)
    except Exception:
        await update.message.reply_text("✅ تم الدفع. تواصل مع الدعم.")
        return

    if kind == "topup":
        p = package(item_id)
        if not p:
            await update.message.reply_text("⚠️ تم الدفع لكن الباقة غير متاحة. تواصل مع الإدارة.")
            return

        inserted = save_topup(
            u.id, p["id"], pay.total_amount, p["points"],
            pay.telegram_payment_charge_id
        )
        new = change_points(u.id, p["points"]) if inserted else points(u.id)

        await update.message.reply_text(
            "🎉 <b>تم الشحن بنجاح!</b>\n\n"
            f"💎 المضاف: <b>{p['points']}</b>\n"
            f"⭐ المدفوع: <b>{pay.total_amount}</b>\n"
            f"💰 رصيدك: <b>{new}</b>",
            parse_mode="HTML"
        )

        await notify_admin(
            context,
            f"💎 <b>شحن جديد</b>\n👤 <code>{u.id}</code>\n"
            f"⭐ {pay.total_amount}\n💎 {p['points']}"
        )

    elif kind == "product":
        p = product(item_id)
        if not p:
            await update.message.reply_text("⚠️ تم الدفع لكن المنتج غير متاح. تواصل مع الإدارة.")
            return

        save_order(u.id, p["id"], pay.total_amount, pay.telegram_payment_charge_id)

        await update.message.reply_text(
            "🎉 <b>تم الدفع بنجاح!</b>\n\n"
            f"🛍️ <b>{p['name']}</b>\n"
            f"⭐ المدفوع: <b>{pay.total_amount}</b>\n\n"
            f"📦 <b>بيانات التسليم:</b>\n<code>{p['delivery']}</code>",
            parse_mode="HTML"
        )

        await notify_admin(
            context,
            f"💰 <b>بيع جديد</b>\n👤 <code>{u.id}</code>\n"
            f"🛍️ {p['name']}\n⭐ {pay.total_amount}"
        )


async def notify_admin(context, text):
    try:
        await context.bot.send_message(ADMIN_ID, text, parse_mode="HTML")
    except Exception:
        logger.exception("admin notify failed")


async def simple_info(update, context):
    q = update.callback_query
    await q.answer()
    data = q.data
    if data == "products":
        ps = products()
        text = "📦 <b>المنتجات</b>\n\n" + (
            "\n".join(f"• {p['name']} — ⭐ {p['price']}" for p in ps)
            if ps else "لا توجد منتجات."
        )
    elif data == "about":
        text = "💎 <b>𝐒𝐈𝐋𝐕𝐄𝐑 𝐒𝐓𝐎𝐑𝐄</b>\n\nمتجر رقمي بدفع Stars وتسليم تلقائي."
    else:
        text = "🆘 <b>الدعم</b>\n\nتواصل مع إدارة المتجر عند وجود مشكلة."
    await q.edit_message_text(
        text, parse_mode="HTML",
        reply_markup=InlineKeyboardMarkup([
            [InlineKeyboardButton("🏠 الرئيسية", callback_data="home")]
        ])
    )


# =========================================================
# ADMIN CORE
# =========================================================

async def myid(update, context):
    """يعرض رقم Telegram للحساب لتسهيل ضبط ADMIN_ID."""
    uid = update.effective_user.id
    status = "👑 أنت الأدمن الحالي" if uid == ADMIN_ID else "⚠️ هذا الحساب ليس الأدمن المحدد"
    await update.message.reply_text(
        f"🆔 <b>رقم حسابك:</b> <code>{uid}</code>\n\n{status}\n"
        f"\nرقم الأدمن داخل الكود: <code>{ADMIN_ID}</code>",
        parse_mode="HTML"
    )


async def admin(update, context):
    ensure_user(update.effective_user)
    if update.effective_user.id != ADMIN_ID:
        await update.message.reply_text("⛔ لوحة الإدارة خاصة بصاحب البوت.")
        return
    await update.message.reply_text(
        "👑 <b>لوحة تحكم 𝐒𝐈𝐋𝐕𝐄𝐑</b>\n\n"
        "تحكم كامل بالمتجر والمستخدمين والنقاط والمنتجات.",
        parse_mode="HTML", reply_markup=admin_kb()
    )


async def admin_panel(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID:
        await q.answer("⛔ غير مصرح.", show_alert=True)
        return
    await q.edit_message_text(
        "👑 <b>لوحة تحكم 𝐒𝐈𝐋𝐕𝐄𝐑</b>\n\nاختر العملية:",
        parse_mode="HTML", reply_markup=admin_kb()
    )


async def ad_stats(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return

    c = conn()
    users = c.execute("SELECT COUNT(*) FROM users").fetchone()[0]
    banned_n = c.execute("SELECT COUNT(*) FROM users WHERE banned=1").fetchone()[0]
    prod = c.execute("SELECT COUNT(*) FROM products WHERE active=1").fetchone()[0]
    order_n = c.execute("SELECT COUNT(*) FROM orders").fetchone()[0]
    sales = c.execute("SELECT COALESCE(SUM(stars),0) FROM orders").fetchone()[0]
    topup_n = c.execute("SELECT COUNT(*) FROM topups").fetchone()[0]
    topup_stars = c.execute("SELECT COALESCE(SUM(stars),0) FROM topups").fetchone()[0]
    topup_points = c.execute("SELECT COALESCE(SUM(points),0) FROM topups").fetchone()[0]
    total_points = c.execute("SELECT COALESCE(SUM(points),0) FROM users").fetchone()[0]
    c.close()

    await q.edit_message_text(
        "📊 <b>إحصائيات كاملة</b>\n\n"
        f"👥 المستخدمون: <b>{users}</b>\n"
        f"🚫 المحظورون: <b>{banned_n}</b>\n"
        f"📦 المنتجات: <b>{prod}</b>\n"
        f"🧾 المبيعات: <b>{order_n}</b>\n"
        f"⭐ نجوم المبيعات: <b>{sales}</b>\n\n"
        f"💎 عمليات الشحن: <b>{topup_n}</b>\n"
        f"⭐ نجوم الشحن: <b>{topup_stars}</b>\n"
        f"💎 النقاط المشحونة: <b>{topup_points}</b>\n"
        f"💰 أرصدة المستخدمين الحالية: <b>{total_points}</b>",
        parse_mode="HTML", reply_markup=back_admin()
    )


async def ad_users(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return

    c = conn()
    rows = c.execute("""
        SELECT user_id,username,first_name,points,banned
        FROM users ORDER BY created_at DESC LIMIT 30
    """).fetchall()
    c.close()

    text = "👥 <b>المستخدمون</b>\n\n"
    if rows:
        for r in rows:
            text += (
                f"{'🚫' if r['banned'] else '✅'} "
                f"<code>{r['user_id']}</code> | "
                f"{r['first_name'] or '-'} | 💎 {r['points']}\n"
            )
    else:
        text += "لا يوجد مستخدمون."

    await q.edit_message_text(text, parse_mode="HTML", reply_markup=back_admin())


async def ad_products(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return
    ps = products()
    text = "📦 <b>إدارة المنتجات</b>\n\n"
    text += "\n".join(
        f"#{p['id']} — {p['name']} — ⭐ {p['price']}" for p in ps
    ) if ps else "لا توجد منتجات."
    await q.edit_message_text(
        text, parse_mode="HTML",
        reply_markup=InlineKeyboardMarkup([
            [InlineKeyboardButton("➕ إضافة", callback_data="ad_add_product")],
            [InlineKeyboardButton("✏️ تعديل", callback_data="ad_edit_product")],
            [InlineKeyboardButton("🗑 حذف", callback_data="ad_delete_product")],
            [InlineKeyboardButton("↩️ لوحة الإدارة", callback_data="admin")]
        ])
    )


async def ad_delete_product(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return
    ps = products()
    buttons = [[InlineKeyboardButton(
        f"🗑 {p['name']} #{p['id']}",
        callback_data=f"dp:{p['id']}"
    )] for p in ps]
    buttons.append([InlineKeyboardButton("↩️ الإدارة", callback_data="admin")])
    await q.edit_message_text(
        "🗑 اختر المنتج للحذف:",
        reply_markup=InlineKeyboardMarkup(buttons)
    )


async def dp_confirm(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return
    pid = int(q.data.split(":")[1])
    await q.edit_message_text(
        "⚠️ تأكيد حذف المنتج؟",
        reply_markup=InlineKeyboardMarkup([
            [InlineKeyboardButton("✅ نعم", callback_data=f"dp_yes:{pid}"),
             InlineKeyboardButton("❌ لا", callback_data="ad_products")]
        ])
    )


async def dp_yes(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return
    pid = int(q.data.split(":")[1])
    delete_product(pid)
    await q.edit_message_text("✅ تم حذف المنتج.", reply_markup=back_admin())


async def ad_packages(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return
    ps = packages()
    text = "💎 <b>باقات الشحن</b>\n\n"
    text += "\n".join(
        f"#{p['id']} — {p['name']} | ⭐ {p['stars']} → 💎 {p['points']}"
        for p in ps
    ) if ps else "لا توجد باقات."
    await q.edit_message_text(
        text, parse_mode="HTML",
        reply_markup=InlineKeyboardMarkup([
            [InlineKeyboardButton("➕ إضافة باقة", callback_data="ad_add_package")],
            [InlineKeyboardButton("🗑 حذف باقة", callback_data="ad_delete_package")],
            [InlineKeyboardButton("↩️ الإدارة", callback_data="admin")]
        ])
    )


async def ad_delete_package(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return
    ps = packages()
    buttons = [[InlineKeyboardButton(
        f"🗑 {p['name']} #{p['id']}",
        callback_data=f"dpk:{p['id']}"
    )] for p in ps]
    buttons.append([InlineKeyboardButton("↩️ الإدارة", callback_data="admin")])
    await q.edit_message_text(
        "🗑 اختر الباقة للحذف:",
        reply_markup=InlineKeyboardMarkup(buttons)
    )


async def dpk_confirm(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return
    pid = int(q.data.split(":")[1])
    await q.edit_message_text(
        "⚠️ تأكيد حذف الباقة؟",
        reply_markup=InlineKeyboardMarkup([
            [InlineKeyboardButton("✅ نعم", callback_data=f"dpk_yes:{pid}"),
             InlineKeyboardButton("❌ لا", callback_data="ad_packages")]
        ])
    )


async def dpk_yes(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return
    delete_package(int(q.data.split(":")[1]))
    await q.edit_message_text("✅ تم حذف الباقة.", reply_markup=back_admin())


async def ad_orders(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return

    c = conn()
    rows = c.execute("""
        SELECT o.id,o.user_id,o.product_id,o.stars,o.created_at,
               p.name
        FROM orders o LEFT JOIN products p ON p.id=o.product_id
        ORDER BY o.id DESC LIMIT 20
    """).fetchall()
    c.close()

    text = "🧾 <b>آخر الطلبات</b>\n\n"
    if rows:
        for r in rows:
            text += (
                f"#{r['id']} | 👤 <code>{r['user_id']}</code> | "
                f"{r['name'] or 'محذوف'} | ⭐ {r['stars']}\n"
            )
    else:
        text += "لا توجد طلبات."

    await q.edit_message_text(text, parse_mode="HTML", reply_markup=back_admin())


async def ad_settings(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return
    status = setting("store_enabled", "1") == "1"
    await q.edit_message_text(
        "⚙️ <b>إعدادات المتجر</b>\n\n"
        f"حالة المتجر: {'🟢 مفتوح' if status else '🔴 مغلق'}",
        parse_mode="HTML",
        reply_markup=InlineKeyboardMarkup([
            [InlineKeyboardButton(
                "🔴 إغلاق المتجر" if status else "🟢 فتح المتجر",
                callback_data="toggle_store"
            )],
            [InlineKeyboardButton("↩️ الإدارة", callback_data="admin")]
        ])
    )


async def toggle_store(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return
    new = "0" if setting("store_enabled", "1") == "1" else "1"
    set_setting("store_enabled", new)
    await ad_settings(update, context)


# =========================================================
# CONVERSATIONS
# =========================================================

async def add_product_start(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return ConversationHandler.END
    context.user_data.clear()
    await q.message.reply_text("➕ أرسل اسم المنتج:")
    return P_NAME


async def p_name(update, context):
    context.user_data["name"] = update.message.text.strip()
    await update.message.reply_text("📝 أرسل وصف المنتج:")
    return P_DESC


async def p_desc(update, context):
    context.user_data["desc"] = update.message.text.strip()
    await update.message.reply_text("⭐ أرسل السعر بالنجوم:")
    return P_PRICE


async def p_price(update, context):
    try:
        v = int(update.message.text.strip())
        if v <= 0: raise ValueError
    except ValueError:
        await update.message.reply_text("❌ أرسل رقماً صحيحاً.")
        return P_PRICE
    context.user_data["price"] = v
    await update.message.reply_text("📦 أرسل بيانات التسليم التي ستصل بعد الدفع:")
    return P_DELIVERY


async def p_delivery(update, context):
    pid = add_product(
        context.user_data["name"],
        context.user_data["desc"],
        context.user_data["price"],
        update.message.text.strip()
    )
    await update.message.reply_text(
        f"✅ تمت إضافة المنتج #{pid}.",
        reply_markup=admin_kb()
    )
    context.user_data.clear()
    return ConversationHandler.END


async def add_package_start(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return ConversationHandler.END
    context.user_data.clear()
    await q.message.reply_text("➕ أرسل اسم الباقة:")
    return PK_NAME


async def pk_name(update, context):
    context.user_data["name"] = update.message.text.strip()
    await update.message.reply_text("⭐ أرسل عدد النجوم:")
    return PK_STARS


async def pk_stars(update, context):
    try:
        v = int(update.message.text.strip())
        if v <= 0: raise ValueError
    except ValueError:
        await update.message.reply_text("❌ أرسل رقماً صحيحاً.")
        return PK_STARS
    context.user_data["stars"] = v
    await update.message.reply_text("💎 أرسل عدد النقاط:")
    return PK_POINTS


async def pk_points(update, context):
    try:
        v = int(update.message.text.strip())
        if v <= 0: raise ValueError
    except ValueError:
        await update.message.reply_text("❌ أرسل رقماً صحيحاً.")
        return PK_POINTS
    pid = add_package(context.user_data["name"], context.user_data["stars"], v)
    await update.message.reply_text(
        f"✅ تمت إضافة الباقة #{pid}.",
        reply_markup=admin_kb()
    )
    context.user_data.clear()
    return ConversationHandler.END


async def points_start(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return ConversationHandler.END
    await q.message.reply_text("💰 أرسل آيدي المستخدم:")
    return U_ID


async def points_uid(update, context):
    try:
        uid = int(update.message.text.strip())
    except ValueError:
        await update.message.reply_text("❌ آيدي غير صحيح.")
        return U_ID
    context.user_data["uid"] = uid
    await update.message.reply_text(
        "أرسل عدد النقاط.\n"
        "مثال: <code>500</code> إضافة أو <code>-100</code> خصم.",
        parse_mode="HTML"
    )
    return U_AMOUNT


async def points_amount(update, context):
    try:
        amount = int(update.message.text.strip())
    except ValueError:
        await update.message.reply_text("❌ رقم غير صحيح.")
        return U_AMOUNT
    uid = context.user_data["uid"]
    new = change_points(uid, amount)
    await update.message.reply_text(
        f"✅ تم تعديل رصيد <code>{uid}</code>.\n"
        f"💎 الرصيد الجديد: <b>{new}</b>",
        parse_mode="HTML",
        reply_markup=admin_kb()
    )
    try:
        await context.bot.send_message(
            uid,
            f"💎 تم تعديل رصيدك من الإدارة.\nرصيدك الحالي: <b>{new}</b>",
            parse_mode="HTML"
        )
    except Exception:
        pass
    context.user_data.clear()
    return ConversationHandler.END


async def search_start(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return ConversationHandler.END
    await q.message.reply_text("🔎 أرسل آيدي المستخدم:")
    return SEARCH_ID


async def search_user(update, context):
    try:
        uid = int(update.message.text.strip())
    except ValueError:
        await update.message.reply_text("❌ آيدي غير صحيح.")
        return SEARCH_ID

    c = conn()
    r = c.execute("SELECT * FROM users WHERE user_id=?", (uid,)).fetchone()
    c.close()

    if not r:
        text = f"❌ لا يوجد مستخدم بالآيدي <code>{uid}</code>."
    else:
        text = (
            "👤 <b>بيانات المستخدم</b>\n\n"
            f"🆔 <code>{r['user_id']}</code>\n"
            f"👤 الاسم: {r['first_name'] or '-'}\n"
            f"🔗 المستخدم: @{r['username'] or '-'}\n"
            f"💎 النقاط: <b>{r['points']}</b>\n"
            f"🚫 محظور: {'نعم' if r['banned'] else 'لا'}"
        )

    await update.message.reply_text(text, parse_mode="HTML", reply_markup=admin_kb())
    return ConversationHandler.END


async def ban_start(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return ConversationHandler.END
    await q.message.reply_text("🚫 أرسل آيدي المستخدم:")
    context.user_data["ban_step"] = True
    return SEARCH_ID


async def ban_user(update, context):
    try:
        uid = int(update.message.text.strip())
    except ValueError:
        await update.message.reply_text("❌ آيدي غير صحيح.")
        return SEARCH_ID

    c = conn()
    r = c.execute("SELECT banned FROM users WHERE user_id=?", (uid,)).fetchone()
    c.close()

    new_state = 0 if r and r["banned"] else 1
    set_ban(uid, new_state)

    await update.message.reply_text(
        f"{'🚫 تم حظر' if new_state else '✅ تم فك حظر'} пользователя <code>{uid}</code>.",
        parse_mode="HTML", reply_markup=admin_kb()
    )
    return ConversationHandler.END


async def broadcast_start(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return ConversationHandler.END
    await q.message.reply_text(
        "📢 أرسل نص الإذاعة.\nأرسل /cancel للإلغاء."
    )
    return BROADCAST


async def broadcast_send(update, context):
    if update.effective_user.id != ADMIN_ID:
        return ConversationHandler.END

    c = conn()
    users = c.execute(
        "SELECT user_id FROM users WHERE banned=0"
    ).fetchall()
    c.close()

    sent = failed = 0
    msg = await update.message.reply_text("📢 جاري الإرسال...")

    for r in users:
        try:
            await context.bot.send_message(r["user_id"], update.message.text)
            sent += 1
        except Exception:
            failed += 1
        await asyncio.sleep(0.03)

    await msg.edit_text(
        f"📢 <b>انتهت الإذاعة</b>\n\n"
        f"✅ ناجح: <b>{sent}</b>\n❌ فشل: <b>{failed}</b>",
        parse_mode="HTML", reply_markup=admin_kb()
    )
    return ConversationHandler.END


# =========================================================
# EDIT PRODUCT
# =========================================================

async def edit_start(update, context):
    q = update.callback_query
    await q.answer()
    if q.from_user.id != ADMIN_ID: return ConversationHandler.END

    ps = products()
    buttons = [[InlineKeyboardButton(
        f"✏️ {p['name']} #{p['id']}",
        callback_data=f"editpick:{p['id']}"
    )] for p in ps]
    buttons.append([InlineKeyboardButton("↩️ الإدارة", callback_data="admin")])

    await q.edit_message_text(
        "✏️ اختر المنتج:",
        reply_markup=InlineKeyboardMarkup(buttons)
    )
    return EDIT_SELECT


async def edit_pick(update, context):
    q = update.callback_query
    await q.answer()
    pid = int(q.data.split(":")[1])
    context.user_data["edit_pid"] = pid

    await q.edit_message_text(
        "اختر ما تريد تعديله:",
        reply_markup=InlineKeyboardMarkup([
            [InlineKeyboardButton("🏷 الاسم", callback_data="ef:name"),
             InlineKeyboardButton("📝 الوصف", callback_data="ef:description")],
            [InlineKeyboardButton("⭐ السعر", callback_data="ef:price"),
             InlineKeyboardButton("📦 التسليم", callback_data="ef:delivery")],
            [InlineKeyboardButton("↩️ الإدارة", callback_data="admin")]
        ])
    )
    return EDIT_FIELD


async def edit_field(update, context):
    q = update.callback_query
    await q.answer()
    field = q.data.split(":")[1]
    context.user_data["edit_field"] = field

    labels = {
        "name": "🏷 أرسل الاسم الجديد:",
        "description": "📝 أرسل الوصف الجديد:",
        "price": "⭐ أرسل السعر الجديد:",
        "delivery": "📦 أرسل بيانات التسليم الجديدة:"
    }

    await q.message.reply_text(labels[field])
    return EDIT_VALUE


async def edit_value(update, context):
    field = context.user_data["edit_field"]
    value = update.message.text.strip()

    if field == "price":
        try:
            value = int(value)
            if value <= 0: raise ValueError
        except ValueError:
            await update.message.reply_text("❌ السعر يجب أن يكون رقماً أكبر من صفر.")
            return EDIT_VALUE

    update_product(context.user_data["edit_pid"], field, value)

    await update.message.reply_text(
        "✅ تم تعديل المنتج بنجاح.",
        reply_markup=admin_kb()
    )
    context.user_data.clear()
    return ConversationHandler.END


# =========================================================
# CALLBACK ROUTER
# =========================================================

async def callbacks(update, context):
    q = update.callback_query
    d = q.data

    if d == "home": return await home(update, context)
    if d == "balance": return await balance(update, context)
    if d == "topup": return await topup(update, context)
    if d == "shop": return await shop(update, context)
    if d.startswith("topup_buy:"): return await topup_buy(update, context)
    if d.startswith("view:"): return await view_product(update, context)
    if d.startswith("buy:"): return await buy(update, context)
    if d in ("products", "about", "support"): return await simple_info(update, context)

    if d == "admin": return await admin_panel(update, context)
    if d == "ad_stats": return await ad_stats(update, context)
    if d == "ad_users": return await ad_users(update, context)
    if d == "ad_products": return await ad_products(update, context)
    if d == "ad_delete_product": return await ad_delete_product(update, context)
    if d.startswith("dp:"): return await dp_confirm(update, context)
    if d.startswith("dp_yes:"): return await dp_yes(update, context)
    if d == "ad_packages": return await ad_packages(update, context)
    if d == "ad_delete_package": return await ad_delete_package(update, context)
    if d.startswith("dpk:"): return await dpk_confirm(update, context)
    if d.startswith("dpk_yes:"): return await dpk_yes(update, context)
    if d == "ad_orders": return await ad_orders(update, context)
    if d == "ad_settings": return await ad_settings(update, context)
    if d == "toggle_store": return await toggle_store(update, context)

    await q.answer()


# =========================================================
# ERROR + BUILD
# =========================================================

async def error_handler(update, context):
    logger.exception("Unhandled exception", exc_info=context.error)


def build_app():
    if not BOT_TOKEN or BOT_TOKEN == "ضع_توكن_البوت_الجديد_هنا":
        raise RuntimeError(
            "❌ ضع توكن البوت الجديد في BOT_TOKEN أعلى الملف."
        )

    init_db()
    app = Application.builder().token(BOT_TOKEN).build()

    add_product_conv = ConversationHandler(
        entry_points=[CallbackQueryHandler(
            add_product_start, pattern=r"^ad_add_product$"
        )],
        states={
            P_NAME: [MessageHandler(filters.TEXT & ~filters.COMMAND, p_name)],
            P_DESC: [MessageHandler(filters.TEXT & ~filters.COMMAND, p_desc)],
            P_PRICE: [MessageHandler(filters.TEXT & ~filters.COMMAND, p_price)],
            P_DELIVERY: [MessageHandler(filters.TEXT & ~filters.COMMAND, p_delivery)],
        },
        fallbacks=[CommandHandler("cancel", cancel)],
        allow_reentry=True
    )

    add_package_conv = ConversationHandler(
        entry_points=[CallbackQueryHandler(
            add_package_start, pattern=r"^ad_add_package$"
        )],
        states={
            PK_NAME: [MessageHandler(filters.TEXT & ~filters.COMMAND, pk_name)],
            PK_STARS: [MessageHandler(filters.TEXT & ~filters.COMMAND, pk_stars)],
            PK_POINTS: [MessageHandler(filters.TEXT & ~filters.COMMAND, pk_points)],
        },
        fallbacks=[CommandHandler("cancel", cancel)],
        allow_reentry=True
    )

    points_conv = ConversationHandler(
        entry_points=[CallbackQueryHandler(
            points_start, pattern=r"^ad_points$"
        )],
        states={
            U_ID: [MessageHandler(filters.TEXT & ~filters.COMMAND, points_uid)],
            U_AMOUNT: [MessageHandler(filters.TEXT & ~filters.COMMAND, points_amount)],
        },
        fallbacks=[CommandHandler("cancel", cancel)],
        allow_reentry=True
    )

    search_conv = ConversationHandler(
        entry_points=[CallbackQueryHandler(
            search_start, pattern=r"^ad_search$"
        )],
        states={
            SEARCH_ID: [MessageHandler(filters.TEXT & ~filters.COMMAND, search_user)]
        },
        fallbacks=[CommandHandler("cancel", cancel)],
        allow_reentry=True
    )

    ban_conv = ConversationHandler(
        entry_points=[CallbackQueryHandler(
            ban_start, pattern=r"^ad_ban$"
        )],
        states={
            SEARCH_ID: [MessageHandler(filters.TEXT & ~filters.COMMAND, ban_user)]
        },
        fallbacks=[CommandHandler("cancel", cancel)],
        allow_reentry=True
    )

    broadcast_conv = ConversationHandler(
        entry_points=[CallbackQueryHandler(
            broadcast_start, pattern=r"^ad_broadcast$"
        )],
        states={
            BROADCAST: [MessageHandler(
                filters.TEXT & ~filters.COMMAND, broadcast_send
            )]
        },
        fallbacks=[CommandHandler("cancel", cancel)],
        allow_reentry=True
    )

    edit_conv = ConversationHandler(
        entry_points=[CallbackQueryHandler(
            edit_start, pattern=r"^ad_edit_product$"
        )],
        states={
            EDIT_SELECT: [CallbackQueryHandler(
                edit_pick, pattern=r"^editpick:\d+$"
            )],
            EDIT_FIELD: [CallbackQueryHandler(
                edit_field, pattern=r"^ef:(name|description|price|delivery)$"
            )],
            EDIT_VALUE: [MessageHandler(
                filters.TEXT & ~filters.COMMAND, edit_value
            )],
        },
        fallbacks=[CommandHandler("cancel", cancel)],
        allow_reentry=True
    )

    app.add_handler(CommandHandler("start", start))
    app.add_handler(CommandHandler("admin", admin))
    app.add_handler(CommandHandler("myid", myid))
    app.add_handler(CommandHandler("cancel", cancel))

    app.add_handler(PreCheckoutQueryHandler(precheckout))
    app.add_handler(MessageHandler(filters.SUCCESSFUL_PAYMENT, successful_payment))

    # Conversations before generic callbacks.
    app.add_handler(add_product_conv)
    app.add_handler(add_package_conv)
    app.add_handler(points_conv)
    app.add_handler(search_conv)
    app.add_handler(ban_conv)
    app.add_handler(broadcast_conv)
    app.add_handler(edit_conv)

    app.add_handler(CallbackQueryHandler(callbacks))
    app.add_error_handler(error_handler)

    return app


async def cancel(update, context):
    context.user_data.clear()
    if update.effective_user.id == ADMIN_ID:
        await update.message.reply_text(
            "❌ تم الإلغاء.", reply_markup=admin_kb()
        )
    else:
        await update.message.reply_text("❌ تم الإلغاء.")
    return ConversationHandler.END


if __name__ == "__main__":
    print("======================================")
    print("𝐒𝐈𝐋𝐕𝐄𝐑 𝐒𝐓𝐎𝐑𝐄 — FULL ADMIN")
    print("======================================")
    application = build_app()
    print("✅ البوت يعمل الآن...")
    application.run_polling(allowed_updates=Update.ALL_TYPES)
