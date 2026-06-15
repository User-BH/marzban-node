#!/usr/bin/env bash
#
# اسکریپت راه‌اندازی خودکار Marzban-Node
# این اسکریپت تمام مراحل نصب را انجام می‌دهد و گواهی SSL را از کاربر دریافت می‌کند.
#
# نحوه اجرا:
#   sudo bash marzban-node-setup.sh
#

set -e  # در صورت بروز خطا، اجرای اسکریپت متوقف می‌شود

# ---------- رنگ‌ها برای خوانایی بهتر ----------
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m' # بدون رنگ

info()  { echo -e "${BLUE}[*]${NC} $1"; }
ok()    { echo -e "${GREEN}[✓]${NC} $1"; }
warn()  { echo -e "${YELLOW}[!]${NC} $1"; }
error() { echo -e "${RED}[✗]${NC} $1"; }

# ---------- بررسی دسترسی روت ----------
if [[ $EUID -ne 0 ]]; then
    error "این اسکریپت باید با دسترسی root اجرا شود. لطفاً از sudo استفاده کنید."
    exit 1
fi

echo ""
echo "=========================================="
echo "      راه‌اندازی خودکار Marzban-Node       "
echo "=========================================="
echo ""

# ---------- ۱) نصب پیش‌نیازها ----------
info "به‌روزرسانی لیست پکیج‌ها و نصب پیش‌نیازها..."
apt-get update
apt-get install -y curl socat git wget unzip
ok "پیش‌نیازها نصب شدند."

# ---------- ۲) نصب داکر ----------
if command -v docker &>/dev/null; then
    ok "داکر از قبل نصب شده است؛ از نصب مجدد صرف‌نظر شد."
else
    info "در حال نصب داکر..."
    curl -fsSL https://get.docker.com | sh
    ok "داکر نصب شد."
fi

# ---------- ۳) کلون کردن مرزبان نود ----------
if [[ -d "$HOME/Marzban-node" ]]; then
    warn "فولدر Marzban-node از قبل وجود دارد؛ از کلون مجدد صرف‌نظر شد."
else
    info "در حال کلون کردن مخزن Marzban-node..."
    git clone https://github.com/Gozargah/Marzban-node "$HOME/Marzban-node"
    ok "مخزن کلون شد."
fi

# ساخت فولدر داده‌های مرزبان نود
mkdir -p /var/lib/marzban-node
ok "فولدر /var/lib/marzban-node آماده شد."

# ---------- ۴) ساخت فایل docker-compose.yml ----------
info "در حال ساخت فایل docker-compose.yml..."
cat > "$HOME/Marzban-node/docker-compose.yml" <<'EOF'
services:
  marzban-node:
    # build: .
    image: gozargah/marzban-node:latest
    restart: always
    network_mode: host
    # env_file: .env
    environment:
      SSL_CLIENT_CERT_FILE: "/var/lib/marzban-node/ssl_client_cert.pem"
      SERVICE_PROTOCOL: "rest"
      XRAY_EXECUTABLE_PATH: "/var/lib/marzban/xray-core/xray"
    volumes:
      - /var/lib/marzban-node:/var/lib/marzban-node
      - /var/lib/marzban:/var/lib/marzban
EOF
ok "فایل docker-compose.yml ساخته شد."

# ---------- ۵) نصب Xray-core ----------
info "در حال دانلود و نصب آخرین نسخه Xray-core..."
mkdir -p /var/lib/marzban/xray-core
cd /var/lib/marzban/xray-core
wget -q https://github.com/XTLS/xray-core/releases/latest/download/Xray-linux-64.zip
unzip -o Xray-linux-64.zip
rm -f Xray-linux-64.zip
ok "Xray-core نصب شد."

# ---------- ۶) دریافت گواهی SSL از کاربر ----------
CERT_PATH="/var/lib/marzban-node/ssl_client_cert.pem"

echo ""
echo "=========================================="
warn "اکنون باید محتوای گواهی Client Certificate را وارد کنید."
echo ""
echo "این گواهی را از پنل مرزبان دریافت می‌کنید:"
echo "  Settings  →  Nodes  →  افزودن/مشاهده نود  →  Certificate"
echo ""
echo "کل محتوا را کپی کنید (شامل خطوط زیر):"
echo "  -----BEGIN CERTIFICATE-----"
echo "  ...."
echo "  -----END CERTIFICATE-----"
echo ""
echo -e "${YELLOW}پس از چسباندن (paste) کل متن، در یک خط خالی جدید عبارت END را تایپ کرده و Enter بزنید.${NC}"
echo "=========================================="
echo ""

# خواندن چندخطی تا زمانی که کاربر END را تایپ کند
> "$CERT_PATH"   # خالی کردن/ساخت فایل
while IFS= read -r line; do
    if [[ "$line" == "END" ]]; then
        break
    fi
    echo "$line" >> "$CERT_PATH"
done

# اعتبارسنجی ساده گواهی
if grep -q "BEGIN CERTIFICATE" "$CERT_PATH" && grep -q "END CERTIFICATE" "$CERT_PATH"; then
    ok "گواهی SSL با موفقیت در $CERT_PATH ذخیره شد."
else
    error "محتوای گواهی معتبر به نظر نمی‌رسد (خطوط BEGIN/END CERTIFICATE یافت نشد)."
    error "می‌توانید فایل را به صورت دستی ویرایش کنید: nano $CERT_PATH"
    exit 1
fi

# ---------- ۷) بالا آوردن کانتینر ----------
info "در حال اجرای docker compose up -d..."
cd "$HOME/Marzban-node"

# سازگاری با هر دو فرمان docker compose و docker-compose
if docker compose version &>/dev/null; then
    docker compose up -d
else
    docker-compose up -d
fi

ok "کانتینر مرزبان نود اجرا شد."

echo ""
echo "=========================================="
ok "نصب با موفقیت به پایان رسید! 🎉"
echo "=========================================="
echo ""
echo "بررسی وضعیت کانتینر:"
echo "  cd ~/Marzban-node && docker compose logs -f"
echo ""
echo "پورت‌های پیش‌فرض مرزبان نود:"
echo "  - 62050 (پورت سرویس)"
echo "  - 62051 (پورت API)"
echo ""
echo "فراموش نکنید این پورت‌ها را در فایروال/سکوریتی‌گروپ سرور باز کنید."
echo ""
