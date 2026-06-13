import logging
import subprocess
import asyncio
import os
import pyautogui  # Thư viện chụp màn hình
import cv2  # Thư viện tối ưu ảnh
from telegram import Bot, Update
from telegram.ext import ApplicationBuilder, ContextTypes, MessageHandler, CommandHandler, filters

# ════════════════════════════════════════════════════════════════
# TELEGRAM ↔ AGENT BRIDGE  (v3 — SMART REPORTING)
# [Thắng → Bot]  Gửi lệnh shell / screenshot / prompt
# [Agent → Thắng] Chủ động nhắn tin, gửi ảnh screenshot
# ════════════════════════════════════════════════════════════════

TOKEN = '8683702392:AAEH8C7hLk8egfyHXlgEmFshP85M6N6D9ss'
MY_CHAT_ID = 902349084  # ID CỦA THẮNG

# Thư mục gốc project Flutter
PROJECT_CWD = r'c:\Users\Admin\Desktop\pickleball_app_fixed\pickleball_app -22 - Copy'

# ── Global application instance ──
application = ApplicationBuilder().token(TOKEN).build()

logging.basicConfig(
    format='%(asctime)s - %(levelname)s - %(message)s',
    level=logging.INFO
)

# ════════════════════════════════════════════════════════════════
# HÀM CHỦ ĐỘNG: Agent nhắn tin cho Thắng
# ════════════════════════════════════════════════════════════════
async def send_to_thang(message: str):
    try:
        await application.bot.send_message(
            chat_id=MY_CHAT_ID,
            text=message,
            parse_mode='Markdown'
        )
    except Exception as e:
        print(f'[ERROR] send_to_thang thất bại: {e}')

# ════════════════════════════════════════════════════════════════
# HÀM CHỤP VÀ GỬI ẢNH MÀN HÌNH
# ════════════════════════════════════════════════════════════════
async def take_screenshot_and_send(update: Update, context: ContextTypes.DEFAULT_TYPE):
    """Chụp màn hình, tối ưu và gửi qua Telegram."""
    bot = context.bot
    status_msg = await update.message.reply_text("📸 Đang chụp ảnh màn hình để báo cáo...")

    try:
        loop = asyncio.get_event_loop()
        
        # 1. Chụp màn hình (Chạy trong executor vì là blocking)
        screenshot_path = os.path.join(PROJECT_CWD, 'temp_screenshot.png')
        await loop.run_in_executor(None, lambda: pyautogui.screenshot(screenshot_path))

        # 2. Tối ưu hóa ảnh (Giảm dung lượng JPEG 80% chất lượng)
        optimized_path = os.path.join(PROJECT_CWD, 'report.jpg')
        def optimize():
            img = cv2.imread(screenshot_path)
            if img is not None:
                cv2.imwrite(optimized_path, img, [cv2.IMWRITE_JPEG_QUALITY, 80])
        await loop.run_in_executor(None, optimize)

        # 3. Gửi ảnh
        if os.path.exists(optimized_path):
            with open(optimized_path, 'rb') as photo_file:
                await bot.send_photo(
                    chat_id=MY_CHAT_ID, 
                    photo=photo_file, 
                    caption="✅ Đây là giao diện hiện tại của App Pickleball, Thắng ơi!"
                )
        
        # 4. Dọn dẹp
        if os.path.exists(screenshot_path): os.remove(screenshot_path)
        if os.path.exists(optimized_path): os.remove(optimized_path)
        await status_msg.delete()

    except Exception as e:
        print(f"⚠️ Lỗi khi chụp/gửi ảnh: {str(e)}")
        await update.message.reply_text(f"❌ Không thể chụp ảnh màn hình: {str(e)}")

# ════════════════════════════════════════════════════════════════
# Chạy lệnh shell async
# ════════════════════════════════════════════════════════════════
async def run_command_async(cmd: str, cwd: str = PROJECT_CWD) -> str:
    loop = asyncio.get_event_loop()
    try:
        # Chuẩn hóa dấu nháy để tránh lỗi shell Windows
        cmd_fixed = cmd.replace("'", '"')
        
        result = await loop.run_in_executor(
            None,
            lambda: subprocess.run(
                f'cd /d "{cwd}" && {cmd_fixed}', 
                shell=True, 
                capture_output=True, 
                text=True,
                encoding='utf-8',
                timeout=120
            )
        )
        output = result.stdout.strip() or result.stderr.strip() or '(Không có output)'
        if len(output) > 3800:
            output = '...(truncated)\n' + output[-3800:]
        return output
    except subprocess.TimeoutExpired:
        return '⏱️ Lệnh chạy quá 2 phút, đã bị hủy.'
    except Exception as e:
        return f'❌ Lỗi nội bộ: {e}'

# ════════════════════════════════════════════════════════════════
# /start
# ════════════════════════════════════════════════════════════════
async def start(update: Update, context: ContextTypes.DEFAULT_TYPE):
    if update.message.chat_id != MY_CHAT_ID:
        await update.message.reply_text("⛔ Không có quyền truy cập.")
        return
        
    await update.message.reply_text(
        f'🤖 *Telegram Agent Bridge v3*\n\n'
        f'📌 *Trạng thái:* Sẵn sàng phục vụ Thắng!\n\n'
        f'*Lệnh đặc biệt:*\n'
        f'• `screenshot` hoặc `chụp ảnh`: Chụp màn hình PC gửi về đây.\n'
        f'• `flutter run`: Tự động khởi động App và chụp ảnh sau 15 giây.\n'
        f'• Lệnh shell: `flutter analyze`, `git status`...\n'
        f'• Prompt tự do: Agent sẽ xử lý code.',
        parse_mode='Markdown'
    )

# ════════════════════════════════════════════════════════════════
# Xử lý tin nhắn
# ════════════════════════════════════════════════════════════════
SHELL_PREFIXES = ('flutter ', 'dart ', 'git ', 'python ', 'pip ', 'dir ',
                  'ls ', 'echo ', 'cat ', 'type ', 'cd ', 'where ')

async def handle_message(update: Update, context: ContextTypes.DEFAULT_TYPE):
    chat_id = update.message.chat_id
    user_text = update.message.text.strip()

    print(f'[TELEGRAM ←] chat_id={chat_id} | "{user_text}"')

    # Bảo mật
    if chat_id != MY_CHAT_ID:
        await update.message.reply_text("⛔ Không có quyền truy cập.")
        return

    # --- CHẾ ĐỘ 1: SCREENSHOT ---
    if user_text.lower() in ("screenshot", "chụp ảnh", "chụp hình"):
        await take_screenshot_and_send(update, context)
        return

    # --- CHẾ ĐỘ 2: SHELL COMMAND ---
    if user_text.lower().startswith(SHELL_PREFIXES):
        await update.message.reply_text(f"🛠️ Đang chạy lệnh Terminal:\n`{user_text}`", parse_mode='Markdown')
        
        # Nếu là flutter run, chạy background và chờ chụp ảnh
        if user_text.lower().startswith('flutter run'):
            # Chạy async cho lệnh chính
            asyncio.create_task(run_command_async(user_text))
            await update.message.reply_text("🚀 Đang khởi động App... Tôi sẽ tự động chụp ảnh khi build xong!")
            await asyncio.sleep(20) # Chờ app lên (tăng lên 20s cho chắc)
            await take_screenshot_and_send(update, context)
            return

        output = await run_command_async(user_text)
        await send_to_thang(f'📋 *Kết quả:* \n```\n{output}\n```')

    # --- CHẾ ĐỘ 3: AGENT PROMPT ---
    else:
        await update.message.reply_text(f"🛠️ Đang chuyển lệnh cho Agent:\n`{user_text}`", parse_mode='Markdown')
        try:
            loop = asyncio.get_event_loop()
            process = await loop.run_in_executor(
                None,
                lambda: subprocess.run(
                    ['antigravity', 'fix', '--prompt', user_text],
                    shell=False,
                    capture_output=True,
                    text=True,
                    encoding='utf-8',
                    cwd=PROJECT_CWD,
                    timeout=180
                )
            )

            if process.returncode == 0:
                result = process.stdout[:3500] or '(Không có output)'
                await send_to_thang(f'✅ *Agent báo cáo:* \n```\n{result}\n```')
            else:
                err = process.stderr[:3500] or process.stdout[:3500] or 'Không rõ lỗi'
                await send_to_thang(f'❌ *Agent gặp lỗi:* \n```\n{err}\n```')

        except Exception as e:
            # Fallback lưu file
            prompt_file = os.path.join(PROJECT_CWD, '.vscode', 'last_prompt.txt')
            with open(prompt_file, 'w', encoding='utf-8') as f:
                f.write(user_text)
            await send_to_thang(
                f'⚠️ *Lệnh `antigravity` chưa tìm thấy.*\n\n'
                f'Prompt đã lưu tại `.vscode/last_prompt.txt`\n'
                f'Agent IDE sẽ tự động đọc và thực hiện.'
            )

# ════════════════════════════════════════════════════════════════
# Main
# ════════════════════════════════════════════════════════════════
if __name__ == '__main__':
    border = '═' * 52
    print(border)
    print('  🤖  TELEGRAM AGENT BRIDGE  v3 — SMART REPORTING')
    print(border)
    print(f'  Token  : {TOKEN[:20]}...')
    print(f'  CHAT_ID: {MY_CHAT_ID}')
    print(f'  Project: {PROJECT_CWD}')
    print(border)
    print()

    application.add_handler(CommandHandler('start', start))
    application.add_handler(MessageHandler(filters.TEXT & (~filters.COMMAND), handle_message))
    application.run_polling()