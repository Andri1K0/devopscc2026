# ----------   Stage 1: build   ----------
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /app

# Dependencies first: this layer is cached while pom.xml is unchanged
COPY pom.xml .
RUN mvn -B dependency:go-offline

COPY src ./src
RUN mvn -B package -DskipTests

# ---------- Stage 2: runtime ----------
FROM eclipse-temurin:21-jre
WORKDIR /app

# Do not run as root
RUN useradd --system --create-home appuser
COPY --from=build /app/target/dev.war app.war
RUN chown appuser:appuser /app
USER appuser

EXPOSE 9090
HEALTHCHECK --interval=15s --timeout=3s --start-period=40s --retries=5 \
  CMD bash -c 'exec 3<>/dev/tcp/127.0.0.1/9090' || exit 1

ENTRYPOINT ["java", "-jar", "app.war"]
