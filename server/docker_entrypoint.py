"""Container-only listener; host publication and a mandatory credential limit access."""
import uvicorn
from .app import validate_deployment

def main():
    validate_deployment()
    uvicorn.run("server.app:app", host="0.0.0.0", port=8765, workers=1,
                ws_max_size=16777216, proxy_headers=False)

if __name__ == "__main__":
    main()
