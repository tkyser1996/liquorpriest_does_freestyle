// --- Start of FINAL main.js ---

const BACKEND_URL = 'http://127.0.0.1:5000';
const launchButton = document.getElementById('launchButton');
const logOutput = document.getElementById('log-output');

function logMessage(message, type = 'info') {
    const p = document.createElement('p');
    p.className = `log-${type}`;
    p.textContent = `[${new Date().toLocaleTimeString()}] ${message}`;
    logOutput.appendChild(p);
    logOutput.scrollTop = logOutput.scrollHeight;
}

async function fingerprintUser() {
    logMessage('Generating user fingerprint...');
    try {
        const hardwareCmd = await Neutralino.os.execCommand('powershell -Command "(Get-WmiObject -Class Win32_Processor).ProcessorId"');
        const hardwareId = hardwareCmd.stdOut.trim();
        
        let activeSteamId64 = 'STEAM_NOT_ACTIVE';

        try {
            // The proven reg.exe command
            const steamCmd = await Neutralino.os.execCommand('reg query HKCU\\Software\\Valve\\Steam\\ActiveProcess /v ActiveUser');
            
            // Use a regular expression to reliably find the hex value in the multi-line output
            const match = steamCmd.stdOut.match(/0x[a-fA-F0-9]+/);

            if (match) {
                const steamId3Hex = match[0];
                const steamId3Decimal = parseInt(steamId3Hex, 16);

                if (!isNaN(steamId3Decimal) && steamId3Decimal > 0) {
                    // Use BigInt for safe large number arithmetic
                    activeSteamId64 = (BigInt(76561197960265728) + BigInt(steamId3Decimal)).toString();
                }
            }
        } catch (e) {
            logMessage("Could not find Steam registry key (this is normal if not logged in).", "info");
        }

        if (!hardwareId) throw new Error("Could not retrieve hardware ID.");
        
        if (activeSteamId64 === 'STEAM_NOT_ACTIVE') {
            logMessage("Could not find an active Steam user. Please ensure Steam is running and you are logged in.", "warn");
        }
        
        logMessage(`Steam ID: ${activeSteamId64}`);
        logMessage('Fingerprint generated successfully.');
        return { hardwareId, activeSteamId64 };

    } catch (e) {
        logMessage(`Fingerprint error: ${e.message}`, 'error');
        throw e;
    }
}

async function authenticateWithBackend(fingerprint) {
    logMessage('Authenticating with backend...');
    try {
        const response = await fetch(`${BACKEND_URL}/auth`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify(fingerprint)
        });
        const data = await response.json();
        if (response.status !== 200) {
            throw new Error(data.error || 'Unknown authentication error.');
        }
        logMessage('Authentication successful. Payload received.', 'success');
        return data.script;
    } catch (e) {
        logMessage(`Authentication failed: ${e.message}`, 'error');
        throw e;
    }
}

async function executePayload(scriptContent) {
    const tempDir = await Neutralino.os.getEnv('TEMP');
    const scriptPath = `${tempDir}\\\\enabler_payload.ps1`;
    try {
        logMessage('Writing payload to temporary file...');
        await Neutralino.filesystem.writeFile(scriptPath, scriptContent);
        logMessage('Executing payload. Please follow instructions in the PowerShell window.', 'warn');
        await Neutralino.os.execCommand(
            `powershell.exe -ExecutionPolicy Bypass -File "${scriptPath}"`, 
            { background: false }
        );
        logMessage('Payload script finished execution.', 'success');
    } catch (e) {
        logMessage(`Payload execution failed: ${e.message}`, 'error');
        throw e;
    } finally {
        logMessage('Cleaning up temporary payload file...');
        await Neutralino.filesystem.remove(scriptPath);
    }
}

async function mainProcess() {
    launchButton.disabled = true;
    launchButton.textContent = 'WORKING...';
    try {
        const fingerprint = await fingerprintUser();
        if (fingerprint.activeSteamId64 === 'STEAM_NOT_ACTIVE') {
            throw new Error("Active Steam user not found. Please log in to Steam.");
        }
        const scriptContent = await authenticateWithBackend(fingerprint);
        await executePayload(scriptContent);
        logMessage('Process complete. Ready for next launch.', 'success');
    } catch (e) {
        logMessage(`Process aborted: ${e.message}`, 'error');
    } finally {
        launchButton.disabled = false;
        launchButton.textContent = 'Launch Game';
    }
}

Neutralino.events.on("ready", () => {
    logMessage("App ready. Click 'Launch Game' to begin.", "success");
    launchButton.disabled = false;
    launchButton.textContent = 'Launch Game';
    launchButton.addEventListener('click', mainProcess);
});

Neutralino.init();