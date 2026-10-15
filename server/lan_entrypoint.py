"""Native TLS entrypoint; a LAN deployment never binds a wildcard address."""
import os
import ssl
import uvicorn
from .lan import LanPolicy


def main():
    policy = LanPolicy(os.environ["AI_CIV_LAN_CONFIG"])
    os.environ["AI_CIV_DEPLOYMENT"] = "lan"
    os.environ["AI_CIV_RESEARCHERS_FILE"] = str(policy.researchers_file)
    uvicorn.run("server.app:app", host=policy.address, port=policy.port, workers=1,
                proxy_headers=False, ssl_certfile=str(policy.certificate), ssl_keyfile=str(policy.private_key),
                ssl_version=ssl.PROTOCOL_TLS_SERVER, ws_max_size=16 * 1024 * 1024)


if __name__ == "__main__":
    main()
