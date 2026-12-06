
import pytest

from app.app import create_app


@pytest.fixture
def client():
    app = create_app()
    app.config["TESTING"] = True

    with app.test_client() as client:
        yield client


def test_home_endpoint(client):
    response = client.get("/")

    assert response.status_code == 200
    assert response.get_json()["application"] == "EasyDeploy"
    assert response.get_json()["status"] == "success"


def test_health_endpoint(client):
    response = client.get("/health")

    assert response.status_code == 200
    assert response.get_json() == {
        "application": "EasyDeploy",
        "status": "healthy"
    }


def test_invalid_endpoint(client):
    response = client.get("/invalid")

    assert response.status_code == 404
