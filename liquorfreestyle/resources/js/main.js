function initApp() {
    Neutralino.init();
}

const BACKEND_URL = 'http://127.0.0.1:5000';
const launchButton = document.getElementById('launchButton');
const logOutput = document.getElementById('log-output');

function logMessage(message, type = 'info') {
    const p = document.createElement('p');
    p.className = `log-${type}`;
    p.textContent = `[${new Date().toLocaleTimeString()}] ${message}`;
    logOutput.appendChild(p);
    logOutput.scrollTop = logOutput.scrollHeight; // Auto-scroll
}

async function fingerprintUser() {
    logMessage('Generating user fingerprint...');
    try {
        const hardwareCmd = await Neutralino.os.execCommand('powershell -Command "(Get-WmiObject -Class Win32_Processor).ProcessorId"');
        const hardwareId = hardwareCmd.stdOut.trim();

        // New, more precise Steam ID logic
        const steamCmd = await Neutralino.os.execCommand(`
            powershell -Command "
                try {
                    $steamid3 = (Get-ItemProperty -Path HKCU:\\Software\\Valve\\Steam\\ActiveProcess -Name ActiveUser -ErrorAction Stop).ActiveUser;
                    $steamid64 = 76561197960265728 + [System.Int64]$steamid3;
                    return $steamid64.ToString();
                } catch {
                    return 'STEAM_NOT_ACTIVE';
                }
            "
        `);
        const activeSteamId64 = steamCmd.stdOut.trim();

        if (!hardwareId) throw new Error("Could not retrieve hardware ID.");
        if (activeSteamId64 === 'STEAM_NOT_ACTIVE') {
            logMessage("Could not find an active Steam user. Please ensure Steam is running.", "warn");
        }

        logMessage('Fingerprint generated successfully.');
        // The backend now receives a single, active SteamID64
        return { hardwareId, activeSteamId64 };

    } catch (e) {
        logMessage(`Fingerprint error: ${e.message}`, 'error');
        throw e;
    }
}

async function authenticateWithBackend(fingerprint) {
    logMessage('Authenticating with backend...');


    console.log('Inspecting Neutralino object:', Neutralino);

    try {
        const response = await Neutralino.net.fetch(`${BACKEND_URL}/auth`, {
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
    const scriptPath = `${tempDir}\\enabler_payload.ps1`;

    try {
        logMessage('Writing payload to temporary file...');
        await Neutralino.filesystem.writeFile(scriptPath, scriptContent);
        
        logMessage('Executing payload. Please follow instructions in the PowerShell window.', 'warn');
        logMessage('The app will wait until the game is closed.', 'info');

        const result = await Neutralino.os.execCommand(
            `powershell.exe -ExecutionPolicy Bypass -File "${scriptPath}"`, 
            { background: false } // Run in foreground so Neutralino waits for it
        );

        logMessage('Payload script finished execution.', 'success');
        logMessage('--- SCRIPT OUTPUT ---', 'info');
        logMessage(result.stdOut, 'info');
        
    } catch (e) {
        logMessage(`Payload execution failed: ${e.message}`, 'error');
        throw e;
    } finally {
        logMessage('Cleaning up temporary payload file...');
        await Neutralino.filesystem.removeFile(scriptPath);
    }
}

async function main() {
    launchButton.disabled = true;
    launchButton.textContent = 'WORKING...';

    try {
        const fingerprint = await fingerprintUser();
        const scriptContent = await authenticateWithBackend(fingerprint);
        await executePayload(scriptContent);
        logMessage('Process complete. Ready for next launch.', 'success');
    } catch (e) {
        // Errors are already logged in their respective functions
        logMessage('Process aborted due to an error.', 'error');
    } finally {
        launchButton.disabled = false;
        launchButton.textContent = 'Launch Game';
    }
}

launchButton.addEventListener('click', main);
initApp();
