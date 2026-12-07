FROM jenkins/jenkins:lts-jdk21

USER root
# Maven + curl for the pipeline (JDK 21 is already in the image)
RUN apt-get update \
 && apt-get install -y --no-install-recommends maven curl \
 && rm -rf /var/lib/apt/lists/*
USER jenkins
