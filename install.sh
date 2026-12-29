
#!/usr/bin/env bash
# ==================================================
# PVP VPS DEPLOY BOT V1
# Ubuntu 24.04 | LXD | Discord.js v14
# ==================================================

set -Eeuo pipefail

APP="/opt/pvp-vps-deploy-bot"
SERVICE="pvp-vps-bot"

GREEN='\033[0;32m'
CYAN='\033[0;36m'
RED='\033[0;31m'
PURPLE='\033[0;35m'
YELLOW='\033[1;33m'
RESET='\033[0m'

fail() {
 echo -e "${RED}[ERROR] $1${RESET}"
 exit 1
}

loading() {
 echo -ne "${CYAN}$1 ${RESET}"
 for ((i=0;i<20;i++)); do
  echo -ne "▓"
  sleep 0.035
 done
 echo -e " ${GREEN}DONE${RESET}"
}

clear

echo -e "${PURPLE}"
echo "  ██████╗ ██╗   ██╗██████╗ "
echo "  ██╔══██╗██║   ██║██╔══██╗"
echo "  ██████╔╝██║   ██║██████╔╝"
echo "  ██╔═══╝ ██║   ██║██╔═══╝ "
echo "  ██║     ╚██████╔╝██║     "
echo "  ╚═╝      ╚═════╝ ╚═╝     "
echo -e "${CYAN}"
echo "       PVP VPS DEPLOY BOT"
echo "       VERSION 1.0"
echo -e "${RESET}"
echo "=================================================="

[[ $EUID -eq 0 ]] || fail "Run as root."

source /etc/os-release

[[ "$ID" == "ubuntu" && "$VERSION_ID" == "24.04" ]] \
 || fail "Ubuntu 24.04 required."

echo
echo -e "${YELLOW}DISCORD CONFIGURATION${RESET}"

read -rp "Discord Bot Token: " BOT_TOKEN
read -rp "Discord Application ID: " CLIENT_ID
read -rp "Admin Discord User ID: " ADMIN_ID

[[ -n "$BOT_TOKEN" ]] || fail "Token missing."
[[ -n "$CLIENT_ID" ]] || fail "Application ID missing."
[[ -n "$ADMIN_ID" ]] || fail "Admin ID missing."

[[ "$CLIENT_ID" =~ ^[0-9]+$ ]] || fail "Invalid Application ID."
[[ "$ADMIN_ID" =~ ^[0-9]+$ ]] || fail "Invalid Admin ID."

loading "Updating system"
apt-get update -y

loading "Installing dependencies"
apt-get install -y curl jq sqlite3 snapd ca-certificates

loading "Installing Node.js"

if ! command -v node >/dev/null 2>&1 ||
 [[ "$(node -p 'Number(process.versions.node.split(".")[0])')" -lt 20 ]]; then
 curl -fsSL https://deb.nodesource.com/setup_22.x | bash -
 apt-get install -y nodejs
fi

loading "Installing LXD"

if ! command -v lxc >/dev/null 2>&1; then
 snap install lxd
fi

mkdir -p "$APP"
chmod 700 "$APP"
cd "$APP"

loading "Creating package.json"

cat > package.json <<'EOF'
{
 "name": "pvp-vps-deploy-bot",
 "version": "1.0.0",
 "private": true,
 "main": "index.js",
 "scripts": {
  "start": "node index.js"
 },
 "dependencies": {
  "discord.js": "^14.19.3",
  "dotenv": "^16.4.7",
  "better-sqlite3": "^11.8.1"
 }
}
EOF

loading "Saving Discord configuration"

umask 077

cat > .env <<EOF
DISCORD_TOKEN=${BOT_TOKEN}
CLIENT_ID=${CLIENT_ID}
ADMIN_IDS=${ADMIN_ID}
EOF

chmod 600 .env
unset BOT_TOKEN

loading "Creating database"

cat > index.js <<'EOF'
require('dotenv').config();

const {
 Client,
 GatewayIntentBits,
 SlashCommandBuilder,
 REST,
 Routes,
 ActionRowBuilder,
 StringSelectMenuBuilder,
 Events,
 EmbedBuilder
} = require('discord.js');

const Database = require('better-sqlite3');

const db = new Database('./data.db');

db.exec(`
CREATE TABLE IF NOT EXISTS deployments (
 id INTEGER PRIMARY KEY AUTOINCREMENT,
 user_id TEXT NOT NULL,
 os TEXT NOT NULL,
 status TEXT DEFAULT 'pending',
 created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);
`);

if (!process.env.DISCORD_TOKEN || !process.env.CLIENT_ID) {
 console.error('Discord configuration missing.');
 process.exit(1);
}

const admins = (process.env.ADMIN_IDS || '')
 .split(',')
 .map(x => x.trim())
 .filter(Boolean);

const client = new Client({
 intents: [GatewayIntentBits.Guilds]
});

const commands = [
 new SlashCommandBuilder()
  .setName('deploy')
  .setDescription('Request VPS deployment'),

 new SlashCommandBuilder()
  .setName('myvps')
  .setDescription('View your deployment requests'),

 new SlashCommandBuilder()
  .setName('status')
  .setDescription('Check bot status'),

 new SlashCommandBuilder()
  .setName('help')
  .setDescription('Show help'),

 new SlashCommandBuilder()
  .setName('admin')
  .setDescription('Admin access')
].map(c => c.toJSON());

async function registerCommands() {
 const rest = new REST({ version: '10' })
  .setToken(process.env.DISCORD_TOKEN);

 await rest.put(
  Routes.applicationCommands(process.env.CLIENT_ID),
  { body: commands }
 );

 console.log('Global commands registered.');
}

client.once(Events.ClientReady, () => {
 console.log(`PVP VPS DEPLOY BOT V1 ONLINE: ${client.user.tag}`);
});

client.on(Events.InteractionCreate, async interaction => {
 try {
  if (interaction.isChatInputCommand()) {
   const cmd = interaction.commandName;

   if (cmd === 'help') {
    return interaction.reply({
     content: '**PVP VPS DEPLOY BOT V1**\n/deploy\n/myvps\n/status\n/admin',
     ephemeral: true
    });
   }

   if (cmd === 'status') {
    return interaction.reply({
     content: 'PVP VPS Deploy Bot V1 is online.',
     ephemeral: true
    });
   }

   if (cmd === 'deploy') {
    const menu = new StringSelectMenuBuilder()
     .setCustomId('pvp_os')
     .setPlaceholder('Select operating system')
     .addOptions(
      {
       label: 'Ubuntu',
       value: 'ubuntu',
       description: 'Ubuntu VPS'
      },
      {
       label: 'Debian',
       value: 'debian',
       description: 'Debian VPS'
      }
     );

    return interaction.reply({
     embeds: [
      new EmbedBuilder()
       .setTitle('PVP VPS DEPLOY BOT V1')
       .setDescription('Select your operating system.')
       .setColor(0x5865F2)
     ],
     components: [
      new ActionRowBuilder().addComponents(menu)
     ],
     ephemeral: true
    });
   }

   if (cmd === 'myvps') {
    const rows = db.prepare(
     'SELECT id, os, status FROM deployments WHERE user_id = ? ORDER BY id DESC'
    ).all(interaction.user.id);

    return interaction.reply({
     content: rows.length
      ? rows.map(r => `#${r.id} | ${r.os} | ${r.status}`).join('\n')
      : 'No deployment requests.',
     ephemeral: true
    });
   }

   if (cmd === 'admin') {
    if (!admins.includes(interaction.user.id)) {
     return interaction.reply({
      content: 'Admin access denied.',
      ephemeral: true
     });
    }

    return interaction.reply({
     content: 'Admin access verified.',
     ephemeral: true
    });
   }
  }

  if (interaction.isStringSelectMenu() &&
      interaction.customId === 'pvp_os') {

   const os = interaction.values[0];

   const result = db.prepare(
    'INSERT INTO deployments (user_id, os) VALUES (?, ?)'
   ).run(interaction.user.id, os);

   return interaction.update({
    content:
     `Request #${result.lastInsertRowid} saved for ${os.toUpperCase()}. ` +
     'Actual VPS provisioning is not enabled in V1.',
    components: [],
    embeds: []
   });
  }
 } catch (error) {
  console.error(error);

  if (!interaction.replied && !interaction.deferred) {
   await interaction.reply({
    content: 'Internal error occurred.',
    ephemeral: true
   });
  }
 }
});

(async () => {
 await registerCommands();
 await client.login(process.env.DISCORD_TOKEN);
})();
EOF

loading "Installing Node packages"
npm install --omit=dev

loading "Creating systemd service"

cat > "/etc/systemd/system/$SERVICE.service" <<EOF
[Unit]
Description=PVP VPS Deploy Bot V1
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=$APP
ExecStart=/usr/bin/node $APP/index.js
Restart=on-failure
RestartSec=5
User=root

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload

echo
echo -e "${GREEN}=============================================="
echo " PVP VPS DEPLOY BOT V1 INSTALLED"
echo "==============================================${RESET}"

systemctl enable --now "$SERVICE"
sleep 2

if systemctl is-active --quiet "$SERVICE"; then
 echo -e "${GREEN}BOT STATUS: ONLINE${RESET}"
else
 echo -e "${RED}BOT FAILED TO START${RESET}"
 journalctl -u "$SERVICE" -n 30 --no-pager
 exit 1
fi

echo
echo "Commands: /deploy /myvps /status /help /admin"
echo "Global commands may take time to appear."
echo "Logs: journalctl -u $SERVICE -f"
echo
echo -e "${YELLOW}Thanks for using PVP VPS Deploy Bot V1!${RESET}"
