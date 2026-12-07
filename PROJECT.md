# DevOps Crash Course — командний проєкт (3 учасники)

**Аплікація:** Contact Service з репозиторію викладача `softservedata/devopscc2026`. Це Spring Boot 3, Java 21, збирається в `dev.war`, працює на порту 9090, REST API `/api/contacts`, база H2 у пам'яті, 4 unit-тести.

**Мета:** автоматизувати шлях коду від `git push` до працюючої аплікації двома незалежними способами (GitHub Actions і Jenkins) і показати, як це працює.

```
                ┌──────────── GitHub ─────────────┐
 git push ──▶   │ Actions: build → test → Docker  │──▶ GHCR (образ)
                │ image                            │        │
                └──────────────────────────────────┘        ▼
                                              self-hosted runner на VM
                                              docker compose up → :9090

 git push ──▶ Jenkins на VM (Poll SCM кожні 2 хв)
              Checkout → Build → Test → Archive → Deploy у Tomcat → Smoke test → :8081/dev
```

## Ролі

| Учасник | Зона відповідальності | Файли |
|---|---|---|
| **1. CI (GitHub Actions)** | Репозиторій, CI-pipeline у хмарі GitHub: збірка, тести, артефакти, Docker-образ у GHCR | `.github/workflows/ci-cd-project.yml` (jobs `build-test`, `docker`) |
| **2. Контейнеризація + CD** | Dockerfile (multi-stage), docker-compose, self-hosted runner на VM, автодеплой | `Dockerfile`, `.dockerignore`, `docker-compose.yml`, job `deploy` |
| **3. Jenkins + Tomcat** | Jenkins і Tomcat у Docker на VM, Jenkinsfile, деплой WAR через Tomcat Manager | `Jenkinsfile`, `infra/**` |

## Порти на VM

| Сервіс | Порт | Адреса з ПК |
|---|---|---|
| Jenkins | 8080 | `http://<VM_IP>:8080` |
| Tomcat (деплой із Jenkins) | 8081 | `http://<VM_IP>:8081/dev/` |
| Аплікація в Docker (деплой із Actions) | 9090 | `http://<VM_IP>:9090/` |

> IP VM: `ip a`. Якщо мережа VirtualBox у режимі NAT, додайте проброс портів 8080, 8081 і 9090 (Settings → Network → Advanced → Port Forwarding) і заходьте на `localhost`. Простіше переключити мережу на **Bridged**.

---

## Крок 0. Підготовка (разом, ~20 хв)

**0.1. Репозиторій** (Учасник 1)
1. Fork `https://github.com/softservedata/devopscc2026` у свій акаунт.
2. Settings → Collaborators → додати Учасників 2 і 3.
3. Скопіювати в репозиторій файли цього проєкту. Наш `Jenkinsfile` **замінює** Jenkinsfile викладача.
4. Settings → Actions → General → Workflow permissions → **Read and write permissions**.

**0.2. VM (Ubuntu)**: бажано 4 ГБ RAM, 2 CPU, 20+ ГБ диска.
```bash
sudo apt update && sudo apt install -y git curl
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER
newgrp docker            # або перелогінитись
docker run --rm hello-world
git clone https://github.com/<ВАШ_ЛОГІН>/devopscc2026.git
cd devopscc2026
```

---

## Учасник 1. CI на GitHub Actions

1. Закомітити `.github/workflows/ci-cd-project.yml` і зробити push у `main`.
2. Вкладка **Actions** → **CI/CD Project**: мають бути зелені `build-test` і `docker`. `deploy` поки пропускається, це нормально.
3. Перевірити результат:
   - внизу сторінки запуску лежать артефакти `dev-war` і `test-reports`;
   - на головній репозиторію з'явився **Packages** → образ `ghcr.io/<логін>/devopscc2026`.
4. Демо падіння (для відео):
   ```bash
   git checkout -b demo-fail
   # у src/test/java/com/softserve/unit/ContactServiceTest.java зламати одне assert
   git commit -am "demo: failing test" && git push -u origin demo-fail
   ```
   Відкрити Pull Request у `main`: pipeline стане **червоним** на тестах, і PR не варто мержити. Потім закрити PR.

**Що розповісти:** тригери (push, PR, ручний запуск); Java 21 з кешем Maven; тести запускає `mvn package`; артефакти; образ публікується тільки після успішних тестів (`needs: build-test`); для логіну в GHCR використовується вбудований `GITHUB_TOKEN`, свої паролі не потрібні.

---

## Учасник 2. Docker + CD через self-hosted runner

**2.1. Перевірити образ локально на VM**
```bash
cd ~/devopscc2026
docker compose up -d --build
docker ps                              # contact-app (healthy)
curl http://localhost:9090/api/contacts
docker compose down
```
**Що розповісти про Dockerfile:** multi-stage. Перший етап (Maven + JDK) збирає WAR, другий містить тільки JRE, тож фінальний образ у кілька разів менший. `pom.xml` копіюється окремо від коду, щоб шар із залежностями кешувався. Контейнер працює не від root, має HEALTHCHECK.

**2.2. Self-hosted runner на VM**

GitHub не може достукатися до VM вдома, тому runner на VM сам ходить до GitHub по завдання.
1. Repo → Settings → Actions → Runners → **New self-hosted runner** → Linux x64.
2. На VM виконати команди, які покаже GitHub (`mkdir actions-runner && cd actions-runner`, `curl …`, `tar xzf …`, `./config.sh --url … --token …`). На всі питання Enter.
3. Запустити як сервіс:
   ```bash
   sudo ./svc.sh install
   sudo ./svc.sh start
   ```
   Runner у списку має стати **Idle**, зелений.
4. Settings → Secrets and variables → Actions → вкладка **Variables** → New variable: `DEPLOY_ENABLED` = `true`.
5. Зробити будь-який коміт у `main`, наприклад змінити `welcome.message` в `application.properties`. Pipeline тепер має 3 зелені jobs: `build-test → docker → deploy`.
6. Відкрити `http://<VM_IP>:9090/`: аплікація оновилася без жодної ручної команди.

**Що розповісти:** чому self-hosted runner, а не SSH (VM закрита ззовні, як у команди 4 на демо); deploy-job робить `docker compose pull` + `up -d` і перевіряє `/api/contacts` (smoke test); якщо аплікація не піднялась, job червоний і в логах видно `docker compose logs`.

---

## Учасник 3. Jenkins + Tomcat

**3.1. Підняти Jenkins і Tomcat**
```bash
cd ~/devopscc2026/infra
# (бажано) змінити паролі в tomcat/tomcat-users.xml
docker compose up -d --build
docker exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword
```
- `http://<VM_IP>:8080`: вставити пароль → **Install suggested plugins** → створити адміна.
- `http://<VM_IP>:8081/manager/html`: логін `admin` / пароль з `tomcat-users.xml`. Має відкритися Tomcat Manager.

**3.2. Credentials для деплою**

Manage Jenkins → Credentials → System → Global → Add Credentials:
- Kind: *Username with password*
- Username: `deployer`, Password: з `tomcat-users.xml`
- ID: **`tomcat-deployer`**

**3.3. Pipeline job**

New Item → `contact-service` → **Pipeline** → OK:
- Definition: **Pipeline script from SCM** → SCM: Git
- Repository URL: `https://github.com/<ВАШ_ЛОГІН>/devopscc2026.git`. Репозиторій публічний, credentials не потрібні.
- Branch: `*/main`, Script Path: `Jenkinsfile`
- Save → **Build Now**. Перший запуск активує тригер Poll SCM.

Очікуваний результат: усі stages зелені (Checkout → Build → Unit Tests → Archive → Deploy to Tomcat → Smoke Test), вкладка **Test Result** показує 4 тести, аплікація доступна на `http://<VM_IP>:8081/dev/`.

**3.4. Автозапуск:** зробити коміт у `main`. Протягом ~2 хвилин Jenkins сам запустить збірку («Started by an SCM change»).

**Що розповісти:** declarative pipeline; чому Poll SCM, а не webhook (Jenkins не видно з інтернету); деплой через Tomcat Manager `/manager/text/deploy` з окремою роллю `manager-script`; пароль зберігається в Jenkins Credentials, а не в коді; smoke test перевіряє API після деплою.

---

## Якщо щось не працює

| Симптом | Причина / рішення |
|---|---|
| Job `docker`: `denied: permission_denied` | Settings → Actions → General → Workflow permissions → Read and write |
| Runner Offline | `cd ~/actions-runner && sudo ./svc.sh status`, при потребі `sudo ./svc.sh start` |
| Deploy: `permission denied … docker.sock` | `sudo usermod -aG docker $USER`, потім `sudo ./svc.sh stop && sudo ./svc.sh start` |
| Jenkins: `mvn: not found` | Образ зібрано не з `infra/jenkins/Dockerfile` → `docker compose up -d --build` |
| Deploy to Tomcat: 401 | Неправильний пароль у credentials `tomcat-deployer` |
| Deploy to Tomcat: 403 | Користувачу потрібна роль `manager-script`, а не `manager-gui` |
| Deploy to Tomcat: 404/405 | URL має бути саме `/manager/text/deploy` (на лекції викладач отримав 405 через це) |
| Smoke test у Tomcat падає | `docker logs tomcat --tail 100` |
| Не відкривається з ПК | Мережа VM: Bridged або проброс портів |
| VM гальмує | Мало RAM: на час Actions-демо зупиніть Jenkins (`docker stop jenkins`) |

---

## Відео демо (~6 хвилин)

**Запис:** OBS Studio, 1920×1080. Записати екран **без звуку** по сценах, потім кожен озвучує свою частину (OBS або будь-який відеоредактор, наприклад Clipchamp чи DaVinci Resolve).

| # | Хто озвучує | Що на екрані | ~Час |
|---|---|---|---|
| 1 | Учасник 1 | Репозиторій, схема з цього файлу, хто що робив | 0:40 |
| 2 | Учасник 1 | Push → Actions: зелені jobs, артефакти, пакет у GHCR; PR з упалим тестом | 1:30 |
| 3 | Учасник 2 | Dockerfile (multi-stage), runner Idle, job deploy, сторінка :9090 зі зміненим повідомленням | 1:30 |
| 4 | Учасник 3 | Jenkins: stages, Test Result, автозапуск «Started by an SCM change», Tomcat Manager, сторінка :8081/dev | 1:30 |
| 5 | Будь-хто | Що вийшло, що було складно (дивись таблицю вище), що можна покращити (Terraform для VM, моніторинг Prometheus+Grafana, PostgreSQL замість H2) | 0:40 |

> Викладач на занятті казав: якщо щось не вийшло, треба сказати, чому саме, і що ви збиралися робити далі. Це теж зараховують.
