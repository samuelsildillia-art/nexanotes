"""NexaNotes : API de prise de notes (application pédagogique VOLONTAIREMENT vulnérable)."""
from flask import Flask

from . import config, db
from .routes import bp


def create_app(test_config=None):
    app = Flask(__name__)
    app.config.from_object(config)
    if test_config:
        app.config.update(test_config)
    db.init_app(app)
    app.register_blueprint(bp)

    @app.after_request
    def set_security_headers(resp):
        resp.headers["Content-Security-Policy"] = "default-src 'self'; frame-ancestors 'none'"
        resp.headers["Permissions-Policy"] = "geolocation=(), microphone=(), camera=()"
        resp.headers["Cache-Control"] = "no-store"
        resp.headers["X-Content-Type-Options"] = "nosniff"
        return resp

    return app