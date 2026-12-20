// =============================================================================
//  Rust Ferrite Egg – Konsolen-Brücke
//  Startet start.sh, schickt Panel-Eingaben per WebRCON an den Server und
//  beendet ihn sauber mit "quit" (Speichern), sonst per SIGINT.
// =============================================================================
'use strict';

const { spawn } = require('node:child_process');
const { createInterface } = require('node:readline');
const WebSocket = require('ws');

const port = process.env.RCON_PORT || '28016';
const pass = process.env.RCON_PASS || '';
const address = `ws://127.0.0.1:${port}/${encodeURIComponent(pass)}`;

const game = spawn('bash', [require('node:path').join(__dirname, 'start.sh')], {
    detached: true,
    stdio: ['ignore', 'inherit', 'inherit'],
});

let rcon = null;
let retry = null;
let stopping = false;
let announced = false;
let msgId = 1000;

function signalGame(signal) {
    if (!game.pid || game.exitCode !== null) return;
    try { process.kill(-game.pid, signal); } catch (e) { if (e.code !== 'ESRCH') throw e; }
}

function send(command) {
    rcon.send(JSON.stringify({ Identifier: ++msgId, Message: command, Name: 'WebRcon' }));
}

function stop(signal = 'SIGINT') {
    if (stopping) return;
    stopping = true;
    if (rcon && rcon.readyState === WebSocket.OPEN) {
        console.log('[Egg] Sende "quit" – Server speichert und beendet sich …');
        send('quit');
        // Sicherheitsnetz, falls der Server hängt
        setTimeout(() => signalGame(signal), 120000).unref();
    } else {
        signalGame(signal);
    }
}

function connect() {
    if (stopping) return;
    rcon = new WebSocket(address, { handshakeTimeout: 3000 });
    rcon.on('open', () => {
        if (!announced) console.log('[Egg] WebRCON verbunden – Konsole bereit.');
        announced = true;
    });
    rcon.on('message', (data) => {
        try {
            const res = JSON.parse(data.toString());
            // Nur Antworten auf eigene Befehle zeigen; Log kommt bereits über die Log-Datei
            if (res.Identifier > 1000 && res.Message) console.log(res.Message);
        } catch { /* keine JSON-Nachricht */ }
    });
    rcon.on('error', () => {});
    rcon.on('close', () => { if (!stopping) retry = setTimeout(connect, 3000); });
}

const input = createInterface({ input: process.stdin, terminal: false });
input.on('line', (line) => {
    const cmd = line.trim();
    if (!cmd) return;
    if (cmd === 'quit' || cmd === 'stop') return stop();
    if (rcon && rcon.readyState === WebSocket.OPEN) send(cmd);
    else console.log('[Egg] WebRCON ist noch nicht bereit – Server startet noch.');
});

process.on('SIGTERM', () => stop('SIGINT'));
process.on('SIGINT', () => stop('SIGINT'));

game.on('error', (e) => { console.error(`[Egg] ${e.message}`); process.exit(1); });
game.on('exit', (code, signal) => {
    stopping = true;
    clearTimeout(retry);
    if (rcon) rcon.terminate();
    input.close();
    process.exit(code ?? (signal ? 0 : 1));
});

// Erst verbinden, wenn der Server realistisch läuft; danach alle 3 s versuchen
setTimeout(connect, Number(process.env.RCON_CONNECT_DELAY || 15000));
