# Practice 10 — Build Once, Run Anywhere

**Student:** Esbolat Madiyar  
**Track:** Part 1 (Docker on the laptop) + Part 2 **Track B** (local `registry:2` + 3 replicas behind HAProxy, no AWS)  
**Date:** 27 November 2026  
**Repository:** `lab10` — @@REPO@@

## 0. Environment

- Windows 11, Docker Desktop 28.5.1, Docker Compose v2.40.2, Git Bash.
- Track B was chosen because the AWS Academy Learner Lab session was not available on this machine; Track B shows the same ideas (registry instead of ECR, HAProxy instead of the ALB).
- Every terminal figure below is the real output of the command, captured while the practice was run (`evidence/rec.sh` prints `$ command`, the output and the exit code). Figure 17 is a real browser screenshot of the HAProxy stats page.

@@FIG p0-versions.txt | Docker and Docker Compose versions@@

### Definition of done

| Item | Where |
|---|---|
| ☑ Dockerfile and the image built (`docker images`) | Figures 3–4 |
| ☑ Two containers from the same image with different colors and hostnames | Figure 5 |
| ☑ A rebuild after a code change where `pip install` shows `CACHED` | Figure 6 |
| ☑ Data in PostgreSQL that survived `docker compose down` | Figures 10–11 |
| ☑ Track B: the image in the local registry (`/v2/_catalog`), requests answered by 3 different containers | Figures 12–17 |
| ☑ Cleanup done and shown | Figures 18–19 |

## Part 1 — Docker on the laptop

### P1. Run someone else's image

`nginx:1.27` was pulled, published as host port 8080 → container port 80, answered with the welcome page, wrote one log line per request; inside the container the OS is Debian 12 and the hostname is the container ID (`4b89e266b206`, the same as in `docker ps`).

@@FIG p1-nginx.txt | P1: nginx container — docker ps, the welcome page, the access log line, os-release and hostname inside, stop and rm@@

### P2–P3. The app and the Dockerfile

`app.py` (Flask, listens on `0.0.0.0:8000`, prints the hostname and `APP_COLOR`), `requirements.txt` (`flask==3.1.3`) and `.dockerignore` (`__pycache__/`, `*.pyc`, `.git`, `.env`) are exactly as in the handout. The three TODOs:

1. `COPY requirements.txt .` + `RUN pip install --no-cache-dir -r requirements.txt` — dependencies first, so this layer is reused when only the code changes;
2. `COPY app.py .` — the code last;
3. `USER appuser` before `CMD ["python", "app.py"]` — the app does not run as root.

@@FIG p3-dockerfile.txt | The completed Dockerfile@@

@@FIG p3-build.txt | docker build, docker images (narxoz-web:v1, 198 MB) and docker history: one line per layer. The pip layer is 15.3 MB; it was already in the build cache of this laptop ("14 hours ago")@@

### P4. One image, two containers

@@FIG p4-two.txt | Two containers from ONE image: different hostnames (container IDs a827d3103b79 / 1b79ad783045), different colors from the environment, and the process runs as appuser@@

The color is not in the image: `blue` is the image default (`ENV APP_COLOR=blue`), `green` was given at run time with `-e APP_COLOR=green`.

### P5. The build cache

`v1` → `v2` in `app.py`, rebuild with the good Dockerfile:

@@FIG p5-cache.txt | Good layer order: RUN pip install is CACHED, only COPY app.py and the steps after it ran; the whole build took 0.4 s@@

The same change (`v2` → `v3`) with `Dockerfile.slow` (`COPY . .` before `pip install`):

@@FIG p5-slow1.txt | Dockerfile.slow, first build@@

@@FIG p5-slow2.txt | Dockerfile.slow after a one-character code change: COPY . . changed, so pip install ran again and downloaded Flask (8.2 s instead of 0.4 s)@@

`app.py` was set back to `v1` afterwards, and `blue`/`green` were removed:

@@FIG p5-rm.txt | docker rm -f blue green@@

### P6. Compose: app + database, data outside the containers

`.env` holds `POSTGRES_PASSWORD` (it is in `.dockerignore` and in `.gitignore`, so it is neither in the image nor in Git). The database publishes **no** port — only `web` is reachable (8080 → 8000).

@@FIG p6-up.txt | docker compose up --build: web answers with color=orange; db has no published port; a table and a row are created@@

@@FIG p6-down.txt | docker compose down removes the containers and the network (0 containers left) but the volume lab10_dbdata stays; after up -d the brand-new db container still returns "survives down"@@

## Part 2, Track B — a local registry and 3 replicas

| AWS (Track A) | What I used (Track B) |
|---|---|
| Amazon ECR repository | `registry:2` container on `localhost:5001` |
| `aws ecr get-login-password \| docker login` | not needed: Docker trusts a plain-HTTP registry on `localhost` |
| `<account>.dkr.ecr.us-east-1.amazonaws.com/narxoz-web:v1` | `localhost:5001/narxoz-web:v1` |
| EC2 instance profile pulls the image | my Docker pulls from the local registry |
| ALB + Auto Scaling group | HAProxy + `deploy.replicas: 3` / `--scale web=3` |

### B1. Push to the registry and pull it back

@@FIG b1-registry.txt | Registry started, image tagged and pushed; /v2/_catalog lists narxoz-web and the tags list shows v1@@

@@FIG b1-pull.txt | The local tag was removed and the image pulled back from the registry — the same digest sha256:a5c36992… as the built v1@@

### B2. Three replicas behind HAProxy

`lab10b/compose.yaml`: `web` uses `image: localhost:5001/narxoz-web:v1` (pulled, not built), `APP_COLOR: purple`, `replicas: 3`, `restart: always`; `lb` is `haproxy:3.0-alpine` with the handout's `haproxy.cfg` (`server-template web 10 web:8000` + Docker DNS resolver: HAProxy finds every replica of the service by name).

@@FIG b2-up.txt | Three containers from the registry image; six requests through HAProxy rotate over three different hostnames (8ab816a2ef9f, 2e730442bbdc, 99164ed92772)@@

@@FIG b2-stop.txt | lab10b-web-2 stopped: all 6 requests still 200, answered by the two remaining containers; --scale web=3 --no-recreate brings it back and the rotation over 3 hostnames returns@@

@@FIG b2-stats.txt | HAProxy stats (CSV): web1–web3 UP; web4–web10 are empty slots of the server-template (no 4th replica to resolve)@@

@@IMG evidence/haproxy-stats.png | Browser screenshot of the HAProxy stats page (http://localhost:8404): 3 of 10 slots UP; web2 shows 2 DOWN transitions and 9 s of downtime from the stop above@@

### Cleanup

The `lab10`/`lab10b` source folders were **not** deleted with `rm -rf` (the last line of the handout's cleanup), because they are the repository for this report; every Docker resource was removed.

@@FIG b3-cleanup.txt | Track B cleanup: lab10b stack down, registry removed@@

@@FIG p7-cleanup.txt | Part 1 cleanup: down -v deletes the volume, 4 image tags untagged plus the registry tag; 0 containers, 0 lab10 volumes and 0 narxoz-web images left (the final grep -c prints 0 and therefore exits 1)@@

## Be ready to explain — answers

1. **Container vs virtual machine.** A VM emulates a whole computer and boots its own kernel and OS on a hypervisor (minutes, GBs). A container is just an isolated process on the host's kernel (namespaces for isolation, cgroups for limits) with its own filesystem from the image. Nothing has to boot — starting a container is starting a process, so it takes milliseconds to a second (my nginx answered 2 s after `docker run`, including the image unpack).
2. **Image vs container on `docker rm`.** The image is the read-only template (layers); the container is one running instance with a thin writable layer on top. `docker rm` deletes the container and its writable layer (anything written inside is gone); the image stays and can start new containers (only `docker image rm` deletes it — and only when no container uses it).
3. **Why `requirements.txt` before `app.py`.** Docker caches each layer and reuses it while the instruction and its input files are unchanged. Dependencies change rarely, the code often. With requirements first, a code change only invalidates `COPY app.py` and later steps: in P5 `pip install` was `CACHED` and the build took 0.4 s. With `COPY . .` first (`Dockerfile.slow`), every code change invalidates the copy and `pip install` ran again (8.2 s, Flask downloaded again).
4. **Where the PostgreSQL data lived.** In the named volume `lab10_dbdata`, mounted at `/var/lib/postgresql/data`, managed by Docker outside the container's writable layer. `docker compose down` removes containers and the network but keeps named volumes, so the new `db` container mounted the same volume and found the row. `down -v` also deletes the volumes — the data is gone (Figure 19 shows the volume removed).
5. **Why containers should be stateless.** Containers are replaced all the time (new version, crash, scaling, another host). If state is inside, it dies with the container and replicas disagree with each other. Stateless replicas are interchangeable, which is what made B2 work: any of the 3 can answer, one can be stopped. On AWS state goes to managed services: databases to RDS/Aurora/DynamoDB, files to S3 (or EFS), sessions/cache to ElastiCache, secrets to SSM Parameter Store / Secrets Manager, logs to CloudWatch.
6. **Track B roles.** The `registry:2` container played the role of **ECR** (a place to push the image once and pull it anywhere — I proved the pull by deleting the local tag first), and **HAProxy** played the role of the **ALB** (one entry point, round robin, health checks every 2 s that took the stopped replica out). For Track A: the EC2 instance gets permission through the **instance profile** (`LabInstanceProfile` → `LabRole`): the AWS CLI on the instance gets temporary credentials from the instance metadata service, so there are no access keys on the instance. `--platform linux/amd64` is needed because t3 instances are x86-64; an image built on an ARM laptop (Apple Silicon) would fail with `exec format error`.
7. **ECS on Fargate.** A **task definition** is the blueprint: the ECR image `narxoz-web:v1`, container port 8000, CPU/memory, environment (`APP_COLOR`), an IAM task-execution role to pull from ECR and send logs to CloudWatch. A **service** keeps a desired number of copies of that task running (desired count 2–3), replaces failed tasks, spreads them over subnets/AZs and registers them in an ALB target group of type `ip`. Fargate runs the tasks without any EC2 instance to manage — it replaces both the instance and my `replicas: 3` + HAProxy setup (with the ALB).
8. **Why a password must never be in the Dockerfile or the image.** Every layer is stored forever in the image and visible with `docker history` / by extracting the layers; the image is pushed to registries and pulled by many people and machines; deleting the file in a later layer doesn't remove it from the earlier one. The same image must also run with different passwords in dev and prod. Secrets are given at run time: `.env`/`env_file` locally (excluded by `.dockerignore` and `.gitignore`), SSM Parameter Store / Secrets Manager on AWS.

## Problems I ran into

| Problem | Fix |
|---|---|
| My first P5 edit with `sed` did not change `app.py` (so the first `v2` build showed even `COPY app.py` as CACHED) | Changed the version with a small Python replace (`evidence/setv.sh`), checked the `return` line with `grep` before every build, and rebuilt — Figures 6 and 8 are the correct runs |
| `pip install` was already cached on the first `v1` build | The layer was in this laptop's build cache from an earlier build of the same Dockerfile lines; the P5 comparison is unaffected because both runs started from the same cache |
| The handout's last cleanup line `rm -rf lab10 lab10b` would delete the work | Kept the source files (they are the repository), removed all Docker resources |

## Repository content

```
lab10/
├── app.py  requirements.txt  .dockerignore
├── Dockerfile  Dockerfile.slow
├── compose.yaml            # web + postgres:17 with the dbdata volume
├── lab10b/
│   ├── compose.yaml        # 3 replicas from localhost:5001/narxoz-web:v1 + HAProxy
│   └── haproxy.cfg
├── evidence/               # rec.sh, setv.sh, build_report.py, haproxy-stats.png
├── REPORT.md
└── .gitignore              # .env, evidence/raw/, *.pdf
```
