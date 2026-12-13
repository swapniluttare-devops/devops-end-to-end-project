pipeline {
    agent any
    environment {
        IMAGE_NAME = "swap221199/devops-flask-app"
    }
    stages {
        stage('Build Docker Image') {
            steps {
                sh "docker build -t ${IMAGE_NAME}:${BUILD_NUMBER} ./app"
            }
        }
        stage('Push to Docker Hub') {
            steps {
                withCredentials([usernamePassword(credentialsId: 'dockerhub-creds', usernameVariable: 'DOCKER_USER', passwordVariable: 'DOCKER_PASS')]) {
                    sh 'echo $DOCKER_PASS | docker login -u $DOCKER_USER --password-stdin'
                    sh "docker push ${IMAGE_NAME}:${BUILD_NUMBER}"
                }
            }
        }
        stage('Deploy to AWS EKS') {
            steps {
                sh "kubectl set image deployment/flask-app-deployment flask-app=${IMAGE_NAME}:${BUILD_NUMBER}"
                sh "kubectl rollout status deployment/flask-app-deployment"
            }
        }
    }
}
