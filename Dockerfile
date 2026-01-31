FROM maven:3.9-eclipse-temurin-17 AS build
WORKDIR /app
COPY pom.xml .
COPY src ./src
RUN mvn clean package -DskipTests

FROM eclipse-temurin:17-jre-alpine
WORKDIR /app

# Install Datadog Java Agent
RUN apk add --no-cache curl && \
    curl -Lo /app/dd-java-agent.jar https://dtdg.co/latest-java-tracer && \
    apk del curl

# Copy application JAR
COPY --from=build /app/target/*.jar app.jar

# Expose port
EXPOSE 8080

# Run with Datadog Java Agent
ENTRYPOINT ["java", \
    "-javaagent:/app/dd-java-agent.jar", \
    "-Ddd.service=datadog-sample-app", \
    "-Ddd.env=${DD_ENV:-production}", \
    "-Ddd.version=${DD_VERSION:-1.0.0}", \
    "-Ddd.trace.enabled=true", \
    "-Ddd.logs.injection=true", \
    "-Ddd.profiling.enabled=true", \
    "-Ddd.trace.analytics.enabled=true", \
    "-Ddd.trace.sample.rate=1.0", \
    "-jar", "app.jar"]
