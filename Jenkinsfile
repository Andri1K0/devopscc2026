pipeline {
    agent any

    // GitHub  cannot reach a VM at home, so  Jenkins checks the repo  itself every 2 minutes
    triggers {
        pollSCM('H/2 * * * *')
    }

    environment {
        TOMCAT_URL = 'http://tomcat:8080'
        APP_PATH   = '/dev'
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Build') {
            steps {
                sh 'mvn -B clean package -DskipTests'
            }
        }

        stage('Unit Tests') {
            steps {
                sh 'mvn -B test'
            }
            post {
                always {
                    junit 'target/surefire-reports/*.xml'
                }
            }
        }

        stage('Archive') {
            steps {
                archiveArtifacts artifacts: 'target/dev.war', fingerprint: true
            }
        }

        stage('Deploy to Tomcat') {
            steps {
                withCredentials([usernamePassword(credentialsId: 'tomcat-deployer',
                                                  usernameVariable: 'TC_USER',
                                                  passwordVariable: 'TC_PASS')]) {
                    sh '''
                        curl --fail -sS -u "$TC_USER:$TC_PASS" -T target/dev.war \
                          "$TOMCAT_URL/manager/text/deploy?path=$APP_PATH&update=true"
                    '''
                }
            }
        }

        stage('Smoke Test') {
            steps {
                sh '''
                    for i in $(seq 1 30); do
                      if curl -fs "$TOMCAT_URL$APP_PATH/api/contacts"; then
                        echo; echo "Application is UP"; exit 0
                      fi
                      sleep 3
                    done
                    echo "Application did not start"; exit 1
                '''
            }
        }
    }

    post {
        success { echo 'Pipeline finished successfully: http://<VM_IP>:8081/dev/' }
        failure { echo 'Pipeline failed: check the Console Output' }
    }
}
