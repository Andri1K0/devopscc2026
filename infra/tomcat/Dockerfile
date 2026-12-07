FROM tomcat:10.1-jdk21

# The official image keeps Manager in webapps.dist, so enable it
RUN cp -r /usr/local/tomcat/webapps.dist/manager /usr/local/tomcat/webapps/

COPY tomcat-users.xml /usr/local/tomcat/conf/tomcat-users.xml
# Allow Manager access from other containers (by default only localhost)
COPY manager-context.xml /usr/local/tomcat/webapps/manager/META-INF/context.xml
