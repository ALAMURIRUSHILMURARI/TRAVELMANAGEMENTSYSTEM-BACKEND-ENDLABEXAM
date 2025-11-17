# ---------- Build stage (requires BuildKit for cache mounts) ----------
# Use an OpenJDK + Maven image to compile and package the app
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /workspace

# Copy only pom first to cache dependency download
COPY pom.xml ./

# Download dependencies (cache the local m2 repo for faster rebuilds with BuildKit)
# If you don't use BuildKit, remove the --mount line and run a normal mvn package
RUN --mount=type=cache,target=/root/.m2 mvn -B -DskipTests dependency:go-offline

# Copy source and build the jar
COPY src ./src
RUN --mount=type=cache,target=/root/.m2 mvn -B -DskipTests clean package

# ---------- Runtime stage ----------
FROM eclipse-temurin:21-jre-alpine
LABEL maintainer="you@example.com"
WORKDIR /app

# Create a non-root user and group
RUN addgroup -S appgroup && adduser -S appuser -G appgroup

# Copy the built jar from build stage into the runtime image
# Use wildcard to capture the built jar (adjust if you know the exact filename)
COPY --from=build /workspace/target/*.jar /app/app.jar

# Make the jar readable and owned by non-root user
RUN chown appuser:appgroup /app/app.jar && chmod 500 /app/app.jar

# Install curl for healthcheck (small, only adds ~1-2MB)
RUN apk add --no-cache curl

# Switch to non-root user
USER appuser

# App runtime configuration
ENV JAVA_OPTS="-Xms256m -Xmx512m"
ENV SERVER_PORT=8081
EXPOSE 8081

# Simple healthcheck that queries Spring Actuator (if available) or root
HEALTHCHECK --interval=15s --timeout=5s --start-period=10s --retries=3 \
  CMD curl -fsS http://localhost:${SERVER_PORT}/actuator/health || curl -fsS http://localhost:${SERVER_PORT}/ || exit 1

# Use shell form so JAVA_OPTS can be expanded from the environment; exec preserves PID 1
ENTRYPOINT ["sh", "-c", "exec java $JAVA_OPTS -jar /app/app.jar"]
