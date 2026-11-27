# Practice 10 — Build Once, Run Anywhere

**Student:** Esbolat Madiyar  
**Track:** Part 1 (Docker on the laptop) + Part 2 **Track B** (local `registry:2` + 3 replicas behind HAProxy, no AWS)  
**Date:** 27 November 2026  
**Repository:** `lab10` — https://github.com/made3ust/lab10

## 0. Environment

- Windows 11, Docker Desktop 28.5.1, Docker Compose v2.40.2, Git Bash.
- Track B was chosen because the AWS Academy Learner Lab session was not available on this machine; Track B shows the same ideas (registry instead of ECR, HAProxy instead of the ALB).
- Every terminal figure below is the real output of the command, captured while the practice was run (`evidence/rec.sh` prints `$ command`, the output and the exit code). Figure 17 is a real browser screenshot of the HAProxy stats page.

```text
$ docker version --format "Client {{.Client.Version}} / Server {{.Server.Version}}"; docker compose version
Client 28.5.1 / Server 28.5.1
Docker Compose version v2.40.2-desktop.1
[exit 0]
```
*Figure 1. Docker and Docker Compose versions*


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

```text
$ docker run -d --name web -p 8080:80 nginx:1.27 >/dev/null; sleep 2; docker ps --filter name=^web$ --format "table {{.ID}}\t{{.Image}}\t{{.Ports}}\t{{.Names}}"
curl -s localhost:8080 | head -n 4
docker logs web 2>/dev/null | tail -1
docker exec web sh -c "grep PRETTY /etc/os-release; hostname"
docker stop web >/dev/null && docker rm web
Unable to find image 'nginx:1.27' locally
1.27: Pulling from library/nginx
56b81cfa547d: Pulling fs layer
1bc5dc8b475d: Pulling fs layer
3b00567da964: Pulling fs layer
dad67da3f26b: Pulling fs layer
979e6233a40a: Pulling fs layer
32e44235e1d5: Pulling fs layer
d2a7ba8dbfee: Pulling fs layer
56b81cfa547d: Download complete
979e6233a40a: Download complete
1bc5dc8b475d: Download complete
32e44235e1d5: Download complete
d2a7ba8dbfee: Download complete
dad67da3f26b: Download complete
dad67da3f26b: Pull complete
3b00567da964: Download complete
56b81cfa547d: Pull complete
1bc5dc8b475d: Pull complete
3b00567da964: Pull complete
979e6233a40a: Pull complete
32e44235e1d5: Pull complete
d2a7ba8dbfee: Pull complete
Digest: sha256:6784fb0834aa7dbbe12e3d7471e69c290df3e6ba810dc38b34ae33d3c1c05f7d
Status: Downloaded newer image for nginx:1.27
CONTAINER ID   IMAGE        PORTS                                     NAMES
4b89e266b206   nginx:1.27   0.0.0.0:8080->80/tcp, [::]:8080->80/tcp   web
<!DOCTYPE html>
<html>
<head>
<title>Welcome to nginx!</title>
172.17.0.1 - - [27/Nov/2026:08:24:54 +0000] "GET / HTTP/1.1" 200 615 "-" "curl/8.12.1" "-"
PRETTY_NAME="Debian GNU/Linux 12 (bookworm)"
4b89e266b206
web
[exit 0]
```
*Figure 2. P1: nginx container — docker ps, the welcome page, the access log line, os-release and hostname inside, stop and rm*


### P2–P3. The app and the Dockerfile

`app.py` (Flask, listens on `0.0.0.0:8000`, prints the hostname and `APP_COLOR`), `requirements.txt` (`flask==3.1.3`) and `.dockerignore` (`__pycache__/`, `*.pyc`, `.git`, `.env`) are exactly as in the handout. The three TODOs:

1. `COPY requirements.txt .` + `RUN pip install --no-cache-dir -r requirements.txt` — dependencies first, so this layer is reused when only the code changes;
2. `COPY app.py .` — the code last;
3. `USER appuser` before `CMD ["python", "app.py"]` — the app does not run as root.

```text
$ cat Dockerfile
FROM python:3.12-slim
WORKDIR /app
# TODO 1: copy ONLY requirements.txt first, so this layer stays cached when only the code changes
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
RUN useradd --create-home appuser
# TODO 2: copy the code
COPY app.py .
ENV APP_COLOR=blue
EXPOSE 8000
# TODO 3: run as an unprivileged user
USER appuser
CMD ["python", "app.py"]
[exit 0]
```
*Figure 3. The completed Dockerfile*


```text
$ docker build -t narxoz-web:v1 . 2>&1 | tail -6; docker images narxoz-web; docker history narxoz-web:v1 | head -12
#11 exporting manifest list sha256:a5c369924a0e1577680ec714d379131c4e741a4a10998ac365020d274899ab37 0.0s done
#11 naming to docker.io/library/narxoz-web:v1
#11 naming to docker.io/library/narxoz-web:v1 done
#11 unpacking to docker.io/library/narxoz-web:v1
#11 unpacking to docker.io/library/narxoz-web:v1 0.3s done
#11 DONE 0.6s
REPOSITORY   TAG       IMAGE ID       CREATED         SIZE
narxoz-web   v1        a5c369924a0e   2 seconds ago   198MB
IMAGE          CREATED         CREATED BY                                      SIZE      COMMENT
a5c369924a0e   2 seconds ago   CMD ["python" "app.py"]                         0B        buildkit.dockerfile.v0
<missing>      2 seconds ago   USER appuser                                    0B        buildkit.dockerfile.v0
<missing>      2 seconds ago   EXPOSE [8000/tcp]                               0B        buildkit.dockerfile.v0
<missing>      2 seconds ago   ENV APP_COLOR=blue                              0B        buildkit.dockerfile.v0
<missing>      2 seconds ago   COPY app.py . # buildkit                        12.3kB    buildkit.dockerfile.v0
<missing>      2 seconds ago   RUN /bin/sh -c useradd --create-home appuser…   69.6kB    buildkit.dockerfile.v0
<missing>      14 hours ago    RUN /bin/sh -c pip install --no-cache-dir -r…   15.3MB    buildkit.dockerfile.v0
<missing>      14 hours ago    COPY requirements.txt . # buildkit              12.3kB    buildkit.dockerfile.v0
<missing>      2 days ago      WORKDIR /app                                    8.19kB    buildkit.dockerfile.v0
<missing>      3 weeks ago     CMD ["python3"]                                 0B        buildkit.dockerfile.v0
<missing>      3 weeks ago     RUN /bin/sh -c set -eux;  for src in idle3 p…   16.4kB    buildkit.dockerfile.v0
[exit 0]
```
*Figure 4. docker build, docker images (narxoz-web:v1, 198 MB) and docker history: one line per layer. The pip layer is 15.3 MB; it was already in the build cache of this laptop ("14 hours ago")*


### P4. One image, two containers

```text
$ docker run -d --name blue -p 8001:8000 narxoz-web:v1; docker run -d --name green -p 8002:8000 -e APP_COLOR=green narxoz-web:v1; sleep 3
curl -s localhost:8001; curl -s localhost:8002
docker exec blue whoami
docker ps --filter name=blue --filter name=green --format "table {{.Names}}\t{{.Image}}\t{{.Ports}}"
a827d3103b79f7c4cb85aaad84824378a9a94fe60f102dce53b43c237b28e32c
1b79ad783045e4fcce6da3b81b4908c87c565f0778af9489d73dd02e96c6995b
Hello from a827d3103b79 | color=blue | v1
Hello from 1b79ad783045 | color=green | v1
appuser
NAMES     IMAGE           PORTS
green     narxoz-web:v1   0.0.0.0:8002->8000/tcp, [::]:8002->8000/tcp
blue      narxoz-web:v1   0.0.0.0:8001->8000/tcp, [::]:8001->8000/tcp
[exit 0]
```
*Figure 5. Two containers from ONE image: different hostnames (container IDs a827d3103b79 / 1b79ad783045), different colors from the environment, and the process runs as appuser*


The color is not in the image: `blue` is the image default (`ENV APP_COLOR=blue`), `green` was given at run time with `-e APP_COLOR=green`.

### P5. The build cache

`v1` → `v2` in `app.py`, rebuild with the good Dockerfile:

```text
$ grep -n "return" app.py; docker build --progress=plain -t narxoz-web:v2 . 2>&1 | grep -E "pip install|CACHED|COPY app.py|DONE"
12:    return f"Hello from {socket.gethostname()} | color={COLOR} | v2\n"
#1 DONE 0.0s
#2 DONE 0.0s
#3 DONE 0.0s
#4 DONE 0.0s
#5 DONE 0.0s
#6 [4/6] RUN pip install --no-cache-dir -r requirements.txt
#6 CACHED
#7 CACHED
#8 CACHED
#9 CACHED
#10 [6/6] COPY app.py .
#10 DONE 0.0s
#11 DONE 0.4s
[exit 0]
```
*Figure 6. Good layer order: RUN pip install is CACHED, only COPY app.py and the steps after it ran; the whole build took 0.4 s*


The same change (`v2` → `v3`) with `Dockerfile.slow` (`COPY . .` before `pip install`):

```text
$ docker build -f Dockerfile.slow -t narxoz-web:slow . 2>&1 | grep -E "^#[0-9]+ \[|DONE" | tail -8
#4 DONE 0.0s
#7 [3/5] COPY . .
#7 DONE 0.0s
#8 [4/5] RUN pip install --no-cache-dir -r requirements.txt
#8 DONE 7.3s
#9 [5/5] RUN useradd --create-home appuser
#9 DONE 0.5s
#10 DONE 1.6s
[exit 0]
```
*Figure 7. Dockerfile.slow, first build*


```text
$ grep -n "return" app.py; docker build --progress=plain -f Dockerfile.slow -t narxoz-web:slow . 2>&1 | grep -E "pip install|CACHED|Successfully installed|COPY \. \.|DONE"
12:    return f"Hello from {socket.gethostname()} | color={COLOR} | v3\n"
#1 DONE 0.0s
#1 DONE 0.0s
#2 DONE 0.0s
#3 DONE 0.0s
#4 DONE 0.0s
#5 DONE 0.0s
#4 DONE 0.0s
#6 CACHED
#7 [3/5] COPY . .
#7 DONE 0.0s
#8 [4/5] RUN pip install --no-cache-dir -r requirements.txt
#8 7.448 Successfully installed blinker-1.9.0 click-8.5.1 flask-3.1.3 itsdangerous-2.2.0 jinja2-3.1.6 markupsafe-3.0.4 werkzeug-3.1.9
#8 7.923 [notice] To update, run: pip install --upgrade pip
#8 DONE 8.2s
#9 DONE 0.5s
#10 DONE 1.7s
[exit 0]
```
*Figure 8. Dockerfile.slow after a one-character code change: COPY . . changed, so pip install ran again and downloaded Flask (8.2 s instead of 0.4 s)*


`app.py` was set back to `v1` afterwards, and `blue`/`green` were removed:

```text
$ docker rm -f blue green
blue
green
[exit 0]
```
*Figure 9. docker rm -f blue green*


### P6. Compose: app + database, data outside the containers

`.env` holds `POSTGRES_PASSWORD` (it is in `.dockerignore` and in `.gitignore`, so it is neither in the image nor in Git). The database publishes **no** port — only `web` is reachable (8080 → 8000).

```text
$ docker compose up -d --build 2>&1 | grep -E "Started|Created|Built"
until docker compose exec -T db pg_isready -U postgres -q; do sleep 1; done
curl -s localhost:8080
docker compose ps --format "table {{.Service}}\t{{.Image}}\t{{.Ports}}"
docker compose exec -T db psql -U postgres -c "CREATE TABLE notes(id serial PRIMARY KEY, txt text);" -c "INSERT INTO notes(txt) VALUES ('survives down');"
 lab10-web  Built
 Network lab10_default  Created
 Volume lab10_dbdata  Created
 Container lab10-db-1  Created
 Container lab10-web-1  Created
 Container lab10-db-1  Started
 Container lab10-web-1  Started
Hello from 09f79fdb38b8 | color=orange | v1
SERVICE   IMAGE         PORTS
db        postgres:17   5432/tcp
web       lab10-web     0.0.0.0:8080->8000/tcp, [::]:8080->8000/tcp
CREATE TABLE
INSERT 0 1
[exit 0]
```
*Figure 10. docker compose up --build: web answers with color=orange; db has no published port; a table and a row are created*


```text
$ docker compose down 2>&1 | tail -4
docker ps -a --filter name=lab10 --format "{{.Names}}" | wc -l
docker volume ls | grep dbdata
docker compose up -d 2>&1 | grep Started
until docker compose exec -T db pg_isready -U postgres -q; do sleep 1; done
docker compose ps --format "table {{.Name}}\t{{.Status}}"
docker compose exec -T db psql -U postgres -c "SELECT txt FROM notes;"
 Container lab10-db-1  Removing
 Container lab10-db-1  Removed
 Network lab10_default  Removing
 Network lab10_default  Removed
0
local     lab10_dbdata
 Container lab10-db-1  Started
 Container lab10-web-1  Started
NAME          STATUS
lab10-db-1    Up 4 seconds
lab10-web-1   Up 3 seconds
      txt      
---------------
 survives down
(1 row)

[exit 0]
```
*Figure 11. docker compose down removes the containers and the network (0 containers left) but the volume lab10_dbdata stays; after up -d the brand-new db container still returns "survives down"*


## Part 2, Track B — a local registry and 3 replicas

| AWS (Track A) | What I used (Track B) |
|---|---|
| Amazon ECR repository | `registry:2` container on `localhost:5001` |
| `aws ecr get-login-password \| docker login` | not needed: Docker trusts a plain-HTTP registry on `localhost` |
| `<account>.dkr.ecr.us-east-1.amazonaws.com/narxoz-web:v1` | `localhost:5001/narxoz-web:v1` |
| EC2 instance profile pulls the image | my Docker pulls from the local registry |
| ALB + Auto Scaling group | HAProxy + `deploy.replicas: 3` / `--scale web=3` |

### B1. Push to the registry and pull it back

```text
$ docker run -d --name registry -p 5001:5000 registry:2 2>&1 | tail -1
docker tag narxoz-web:v1 localhost:5001/narxoz-web:v1
docker push localhost:5001/narxoz-web:v1 2>&1 | tail -3
curl -s localhost:5001/v2/_catalog
curl -s localhost:5001/v2/narxoz-web/tags/list
bd4e2d2b99cc261609fca89e34d131189d9602a6578687ed90007d41fc822e84
2ee24a71928b: Pushed
37fb86c2a767: Pushed
v1: digest: sha256:a5c369924a0e1577680ec714d379131c4e741a4a10998ac365020d274899ab37 size: 856
{"repositories":["narxoz-web"]}
{"name":"narxoz-web","tags":["v1"]}
[exit 0]
```
*Figure 12. Registry started, image tagged and pushed; /v2/_catalog lists narxoz-web and the tags list shows v1*


```text
$ docker image rm localhost:5001/narxoz-web:v1
docker pull localhost:5001/narxoz-web:v1 2>&1 | tail -3
docker images --format "table {{.Repository}}\t{{.Tag}}\t{{.ID}}\t{{.Size}}" | grep -E "REPOSITORY|narxoz-web"
Untagged: localhost:5001/narxoz-web:v1
Digest: sha256:a5c369924a0e1577680ec714d379131c4e741a4a10998ac365020d274899ab37
Status: Downloaded newer image for localhost:5001/narxoz-web:v1
localhost:5001/narxoz-web:v1
REPOSITORY                  TAG          IMAGE ID       SIZE
narxoz-web                  slow         90f42dcc5124   198MB
narxoz-web                  v2           9ae4207af2e9   198MB
narxoz-web                  v1           a5c369924a0e   198MB
localhost:5001/narxoz-web   v1           a5c369924a0e   198MB
[exit 0]
```
*Figure 13. The local tag was removed and the image pulled back from the registry — the same digest sha256:a5c36992… as the built v1*


### B2. Three replicas behind HAProxy

`lab10b/compose.yaml`: `web` uses `image: localhost:5001/narxoz-web:v1` (pulled, not built), `APP_COLOR: purple`, `replicas: 3`, `restart: always`; `lb` is `haproxy:3.0-alpine` with the handout's `haproxy.cfg` (`server-template web 10 web:8000` + Docker DNS resolver: HAProxy finds every replica of the service by name).

```text
$ docker compose up -d 2>&1 | grep -E "Started|Pull"
sleep 8
docker compose ps --format "table {{.Name}}\t{{.Image}}\t{{.Status}}"
for i in $(seq 1 6); do curl -s localhost:8090; done
 lb Pulling 
 4f4fb700ef54 Pulling fs layer 
 9d74073ba91d Pulling fs layer 
 e7b3c7ba55ff Pulling fs layer 
 43a4049d98a9 Pulling fs layer 
 f10961e6133d Pulling fs layer 
 4f4fb700ef54 Pull complete 
 9d74073ba91d Pull complete 
 43a4049d98a9 Pull complete 
 f10961e6133d Pull complete 
 e7b3c7ba55ff Pull complete 
 lb Pulled 
 Container lab10b-web-1  Started
 Container lab10b-web-3  Started
 Container lab10b-web-2  Started
 Container lab10b-lb-1  Started
NAME           IMAGE                          STATUS
lab10b-lb-1    haproxy:3.0-alpine             Up 10 seconds
lab10b-web-1   localhost:5001/narxoz-web:v1   Up 11 seconds
lab10b-web-2   localhost:5001/narxoz-web:v1   Up 10 seconds
lab10b-web-3   localhost:5001/narxoz-web:v1   Up 11 seconds
Hello from 8ab816a2ef9f | color=purple | v1
Hello from 2e730442bbdc | color=purple | v1
Hello from 99164ed92772 | color=purple | v1
Hello from 8ab816a2ef9f | color=purple | v1
Hello from 2e730442bbdc | color=purple | v1
Hello from 99164ed92772 | color=purple | v1
[exit 0]
```
*Figure 14. Three containers from the registry image; six requests through HAProxy rotate over three different hostnames (8ab816a2ef9f, 2e730442bbdc, 99164ed92772)*


```text
$ docker stop lab10b-web-2
sleep 5
for i in $(seq 1 6); do curl -s -o /dev/null -w "%{http_code} " localhost:8090; done; echo
for i in $(seq 1 4); do curl -s localhost:8090; done
docker compose up -d --scale web=3 --no-recreate 2>&1 | grep -E "Start"
sleep 6
for i in $(seq 1 6); do curl -s localhost:8090; done
lab10b-web-2
200 200 200 200 200 200 
Hello from 8ab816a2ef9f | color=purple | v1
Hello from 99164ed92772 | color=purple | v1
Hello from 8ab816a2ef9f | color=purple | v1
Hello from 99164ed92772 | color=purple | v1
 Container lab10b-web-2  Starting
 Container lab10b-web-2  Started
Hello from 8ab816a2ef9f | color=purple | v1
Hello from 2e730442bbdc | color=purple | v1
Hello from 99164ed92772 | color=purple | v1
Hello from 8ab816a2ef9f | color=purple | v1
Hello from 2e730442bbdc | color=purple | v1
Hello from 99164ed92772 | color=purple | v1
[exit 0]
```
*Figure 15. lab10b-web-2 stopped: all 6 requests still 200, answered by the two remaining containers; --scale web=3 --no-recreate brings it back and the rotation over 3 hostnames returns*


```text
$ curl -s "localhost:8404/;csv" | cut -d, -f1,2,18 | grep -E "^web_servers,web[0-9]|svname"
# pxname,svname,status
web_servers,web1,UP
web_servers,web2,UP
web_servers,web3,UP
web_servers,web4,MAINT (resolution)
web_servers,web5,MAINT (resolution)
web_servers,web6,MAINT (resolution)
web_servers,web7,MAINT (resolution)
web_servers,web8,MAINT (resolution)
web_servers,web9,MAINT (resolution)
web_servers,web10,MAINT (resolution)
[exit 0]
```
*Figure 16. HAProxy stats (CSV): web1–web3 UP; web4–web10 are empty slots of the server-template (no 4th replica to resolve)*


![Browser screenshot of the HAProxy stats page (http://localhost:8404): 3 of 10 slots UP; web2 shows 2 DOWN transitions and 9 s of downtime from the stop above](evidence/haproxy-stats.png)
*Figure 17. Browser screenshot of the HAProxy stats page (http://localhost:8404): 3 of 10 slots UP; web2 shows 2 DOWN transitions and 9 s of downtime from the stop above*


### Cleanup

The `lab10`/`lab10b` source folders were **not** deleted with `rm -rf` (the last line of the handout's cleanup), because they are the repository for this report; every Docker resource was removed.

```text
$ docker compose down 2>&1 | tail -2
cd ../lab10
docker rm -f registry
 Network lab10b_default  Removing
 Network lab10b_default  Removed
registry
[exit 0]
```
*Figure 18. Track B cleanup: lab10b stack down, registry removed*


```text
$ docker compose down -v 2>&1 | tail -3
docker image rm narxoz-web:v1 narxoz-web:v2 narxoz-web:slow lab10-web 2>&1 | grep -c Untagged
docker image rm narxoz-web:v1-amd64 localhost:5001/narxoz-web:v1 2>/dev/null | head -1
docker ps -a --filter name=lab10 --filter name=registry --format "{{.Names}}" | wc -l
docker volume ls | grep -c lab10_dbdata
docker images | grep -c narxoz-web
 Volume lab10_dbdata  Removing
 Volume lab10_dbdata  Removed
 Network lab10_default  Removed
4
Untagged: localhost:5001/narxoz-web:v1
0
0
0
[exit 1]
```
*Figure 19. Part 1 cleanup: down -v deletes the volume, 4 image tags untagged plus the registry tag; 0 containers, 0 lab10 volumes and 0 narxoz-web images left (the final grep -c prints 0 and therefore exits 1)*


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
