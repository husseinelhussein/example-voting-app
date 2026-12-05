# Vote image smoke test

## What the check verifies

The `Vote image smoke test` workflow runs on `pull_request` events and performs one focused check:

1. Checks out the pull request's proposed code.
2. Builds the `final` stage of `vote/Dockerfile` with `vote/` as the Docker build context.
3. Starts a container from that newly built image and publishes container port 80 to `127.0.0.1:18080` on the runner.
4. Retries `GET http://127.0.0.1:18080/` for up to 60 seconds while Gunicorn starts.
5. Passes only when the response status is exactly HTTP 200.

The job fails if the container exits, the request does not return HTTP 200, or the bounded startup window expires. On failure, the workflow prints the container logs before removing the test container. The job has only `contents: read` permission, uses no secrets, and does not push the image.

## How to rerun it

- Push another commit to the pull request, which triggers the `synchronize` event.
- Reopen the pull request if needed, which triggers the `reopened` event.
- In the GitHub **Actions** tab, open the latest `Vote image smoke test` run and select **Re-run jobs**.

For a local equivalent, from the repository root:

```bash
docker build --target final -f vote/Dockerfile -t vote-smoke:pr vote

docker run -d \
  --name vote-smoke-local \
  --publish 127.0.0.1:18080:80 \
  vote-smoke:pr

curl --fail --show-error http://127.0.0.1:18080/
docker logs vote-smoke-local
docker rm -f vote-smoke-local
```

The local command above should be retried while the application starts; the CI workflow performs that retry loop automatically.

## Limitation

The smoke test verifies only that the image starts and serves the vote application's root page with HTTP 200. It does not submit a vote, exercise Redis, or test the `result` and `worker` services.
