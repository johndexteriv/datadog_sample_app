FROM maven:3.9-eclipse-temurin-17 AS build
WORKDIR /app
COPY pom.xml .
COPY src ./src
RUN mvn clean package -DskipTests

FROM eclipse-temurin:17-jre-alpine
WORKDIR /app

# OpenTelemetry Java agent (sends OTLP to collector; replace Datadog agent)
ARG OTEL_AGENT_VERSION=1.32.0
RUN apk add --no-cache curl && \
    curl -sSLo /app/opentelemetry-javaagent.jar \
    "https://github.com/open-telemetry/opentelemetry-java-instrumentation/releases/download/v${OTEL_AGENT_VERSION}/opentelemetry-javaagent-${OTEL_AGENT_VERSION}.jar" && \
    apk del curl

# Copy application JAR
COPY --from=build /app/target/*.jar app.jar

EXPOSE 8080

# Run with OpenTelemetry Java agent. OTEL_* env vars set in k8s deployment (OTEL_EXPORTER_OTLP_ENDPOINT → collector).
ENTRYPOINT ["java", \
    "-javaagent:/app/opentelemetry-javaagent.jar", \
    "-Dotel.service.name=datadog-sample-app", \
    "-Dotel.env=production", \
    "-Dotel.traces.exporter=otlp", \
    "-Dotel.metrics.exporter=otlp", \
    "-Dotel.logs.exporter=otlp", \
    "-jar", "app.jar"]
