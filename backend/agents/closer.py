# closer.py - Google Sheets CRM sync for the Closer agent
# Appends opportunity rows to a Google Sheet when credentials are configured.
# Falls back to simulation mode when GOOGLE_SHEET_ID / GOOGLE_CREDENTIALS_JSON
# are not set in the environment.

from __future__ import annotations

import json
import os
from datetime import datetime

# ---------------------------------------------------------------------------
# Lazy-loaded globals
# ---------------------------------------------------------------------------
_sheets_service = None


def has_google_creds() -> bool:
    """Return True if both GOOGLE_SHEET_ID and GOOGLE_CREDENTIALS_JSON are set."""
    return bool(os.getenv("GOOGLE_SHEET_ID")) and bool(os.getenv("GOOGLE_CREDENTIALS_JSON"))


def _get_sheets_service():
    """Build and cache the Google Sheets API service (lazy)."""
    global _sheets_service
    if _sheets_service is not None:
        return _sheets_service

    from google.oauth2.service_account import Credentials
    from googleapiclient.discovery import build

    creds_json = os.getenv("GOOGLE_CREDENTIALS_JSON", "")
    creds_data = json.loads(creds_json)
    creds = Credentials.from_service_account_info(
        creds_data,
        scopes=["https://www.googleapis.com/auth/spreadsheets"],
    )
    _sheets_service = build("sheets", "v4", credentials=creds)
    return _sheets_service


def append_to_sheet(lead: dict) -> dict:
    """Append one opportunity row to the configured Google Sheet.

    Parameters
    ----------
    lead : dict
        Lead dict with keys: company, role, location, icp_score,
        budget, last_log (email subject), status.

    Returns
    -------
    dict
        ``{"ok": True}`` on success, ``{"ok": False, "error": str}`` on failure.
    """
    try:
        service = _get_sheets_service()
        sheet_id = os.getenv("GOOGLE_SHEET_ID", "")

        row = [
            datetime.now().isoformat(),
            lead.get("company", ""),
            lead.get("role", ""),
            lead.get("location", ""),
            lead.get("icp_score", 0),
            lead.get("budget", ""),
            lead.get("last_log", ""),       # email subject
            lead.get("status", "Opportunity"),
        ]

        service.spreadsheets().values().append(
            spreadsheetId=sheet_id,
            range="Sheet1!A:H",
            valueInputOption="USER_ENTERED",
            insertDataOption="INSERT_ROWS",
            body={"values": [row]},
        ).execute()

        return {"ok": True}
    except Exception as e:
        return {"ok": False, "error": str(e)[:120]}
