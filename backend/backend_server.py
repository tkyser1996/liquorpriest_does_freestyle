import os
from flask import Flask, request, jsonify
from flask_cors import CORS # <--- 1. IMPORT THIS
import json

app = Flask(__name__)
CORS(app)

# Load the list of authorized users from a separate JSON file
with open('authorized_users.json', 'r') as f:
    authorized_users = json.load(f)

PAYLOAD_SCRIPT_PATH = os.path.join('payload', 'Enable-Filters.ps1')

@app.route('/auth', methods=['POST'])
def authenticate():
    """
    Authenticates a user based on hardware ID and the active SteamID64.
    If authorized, returns the PowerShell payload script.
    """
    try:
        data = request.get_json()
        hardware_id = data.get('hardwareId')
        active_steam_id = data.get('activeSteamId64') # Expecting the new field

        print(f"Auth request from HWID: {hardware_id} | Active SteamID64: {active_steam_id}")

        if not all([hardware_id, active_steam_id]):
            return jsonify({"error": "Missing hardware ID or active Steam ID"}), 400

        # Check if the hardware ID is in our authorized list
        user_profile = authorized_users.get(hardware_id)
        if not user_profile:
            print(f"-> DENIED: Hardware ID not found.")
            return jsonify({"error": "User not found. Your hardware ID is not authorized."}), 403

        # Check if the active SteamID64 is in their allowed list
        if active_steam_id not in user_profile.get("allowedSteamIds", []):
            print(f"-> DENIED: Active Steam ID '{active_steam_id}' is not in the allowed list.")
            return jsonify({"error": "This Steam account is not authorized for this hardware."}), 403

        # If all checks pass, send the payload script
        username = user_profile.get('username', 'Unknown')
        print(f"-> GRANTED: User '{username}' authorized. Sending payload.")
        
        with open(PAYLOAD_SCRIPT_PATH, 'r') as ps_file:
            script_content = ps_file.read()

        return jsonify({"script": script_content})

    except Exception as e:
        print(f"An error occurred: {e}")
        return jsonify({"error": "Internal server error"}), 500

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000, debug=True)