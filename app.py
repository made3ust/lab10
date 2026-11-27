import os
import socket

from flask import Flask

app = Flask(__name__)
COLOR = os.environ.get("APP_COLOR", "blue")


@app.get("/")
def hello():
    return f"Hello from {socket.gethostname()} | color={COLOR} | v1\n"


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8000)
