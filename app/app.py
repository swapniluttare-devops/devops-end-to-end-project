from flask import Flask, jsonify
import os

app = Flask(__name__)

@app.route("/")
def home():
    return "<h1>Namaskar! DevOps End-to-End Project Live aahe!</h1>"

@app.route("/health")
def health():
    return jsonify(status="UP", environment=os.getenv("ENV", "dev")), 200

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
