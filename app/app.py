
from flask import Flask, jsonify


def create_app():
    """Create and configure the EasyDeploy Flask application."""

    app = Flask(__name__)

    @app.route("/", methods=["GET"])
    def home():
        return jsonify({
            "application": "EasyDeploy",
            "description": "Automated Application Deployment and Monitoring System",
            "message": "Application is running successfully",
            "status": "success"
        }), 200

    @app.route("/health", methods=["GET"])
    def health():
        return jsonify({
            "application": "EasyDeploy",
            "status": "healthy"
        }), 200

    return app


app = create_app()


if __name__ == "__main__":
    app.run(
        host="0.0.0.0",
        port=5000,
        debug=False
    )
