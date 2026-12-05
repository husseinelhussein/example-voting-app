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

The workflow delegates container startup, readiness retries, HTTP verification, log capture, and cleanup to `.github/scripts/vote-image-smoke-test.sh`.

For a local equivalent, from the repository root:

```bash
docker build --target final -f vote/Dockerfile -t vote-smoke:pr vote
HOST_PORT=18080 IMAGE_NAME=vote-smoke:pr bash .github/scripts/vote-image-smoke-test.sh
```

The script retries while the application starts, requires an exact HTTP 200 response, prints container logs on failure, and removes the test container afterward.

## Limitation

The smoke test verifies only that the image starts and serves the vote application's root page with HTTP 200. It does not submit a vote, exercise Redis, or test the `result` and `worker` services.
