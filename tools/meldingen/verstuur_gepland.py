"""Verstuurt de geplande meldingen die nu aan de beurt zijn.
Draait via GitHub Actions (zie .github/workflows/meldingen.yml)."""
from core import verstuur_gepland

if __name__ == "__main__":
    for regel in verstuur_gepland() or ["Niets te versturen."]:
        print(regel)
