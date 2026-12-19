import os
from locust import HttpUser, task, between


class AlumnoAPI(HttpUser):
    wait_time = between(2, 5)

    def on_start(self):
        self.client.headers.update({
            "Authorization": f"Bearer {os.environ['TEST_TOKEN']}"
        })

    @task
    def consultar_agenda(self):
        self.client.get(
            "/student-tasks/me",
            params={"task_date": os.environ["TEST_DATE"]},
            name="/student-tasks/me",
        )
