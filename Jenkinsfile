pipeline {
    agent none

    options {
        skipDefaultCheckout()
        disableConcurrentBuilds()
        timestamps()
        timeout(time: 30, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '10'))
    }

    triggers {
        pollSCM('H/2 * * * *')
    }

    environment {
        IMAGE_NAME = 'mashhood101/nodejs-jenkins-app'
        APP_NAMESPACE = 'nodejs-jenkins-app'
        APP_DEPLOYMENT = 'nodejs-jenkins-app'
    }

    stages {
        stage('Application CI') {
            agent {
                label 'docker-builder'
            }

            stages {
                stage('Checkout') {
                    steps {
                        deleteDir()
                        checkout scm

                        script {
                            env.GIT_COMMIT = bat(
                                script: '@git rev-parse HEAD',
                                returnStdout: true
                            ).trim()
                        }

                        bat 'git log -1 --oneline'
                    }
                }

                stage('Test and Build') {
                    steps {
                        powershell '''
                            & ./scripts/ci/build.ps1
                        '''
                    }
                }

                stage('Runtime Verification') {
                    steps {
                        powershell '''
                            & ./scripts/ci/verify-container.ps1
                        '''
                    }
                }

                stage('Container Security Scan') {
                    steps {
                        powershell '''
                            & ./scripts/ci/scan.ps1
                        '''
                    }
                }

                stage('Publish Image') {
                    steps {
                        withCredentials([
                            usernamePassword(
                                credentialsId: 'dockerhub-credentials',
                                usernameVariable: 'DOCKERHUB_USERNAME',
                                passwordVariable: 'DOCKERHUB_TOKEN'
                            )
                        ]) {
                            powershell '''
                                & ./scripts/ci/publish.ps1
                            '''
                        }
                    }
                }

                stage('Validate Manifests') {
                    steps {
                        powershell '''
                            & ./scripts/ci/validate-manifests.ps1
                        '''

                        stash(
                            name: 'release',
                            includes: 'rendered/production.yaml,image-reference.txt'
                        )

                        archiveArtifacts(
                            artifacts: 'rendered/production.yaml,image-reference.txt',
                            fingerprint: true
                        )
                    }
                }
            }
        }

        stage('Deploy to Kubernetes') {
            agent {
                kubernetes {
                    cloud 'kubernetes'

                    yaml '''
apiVersion: v1
kind: Pod
spec:
  serviceAccountName: jenkins-deployer
  automountServiceAccountToken: true

  nodeSelector:
    kubernetes.io/hostname: vmi3039186

  securityContext:
    runAsNonRoot: true
    runAsUser: 1000
    runAsGroup: 1000
    seccompProfile:
      type: RuntimeDefault

  containers:
    - name: jnlp
      securityContext:
        allowPrivilegeEscalation: false
        capabilities:
          drop:
            - ALL
      resources:
        requests:
          cpu: 100m
          memory: 128Mi
        limits:
          cpu: 500m
          memory: 384Mi
'''
                }
            }

            stages {
                stage('Prepare Deployment') {
                    steps {
                        unstash 'release'

                        sh '''
                            set -eu

                            curl -fsSLo kubectl \
                              https://dl.k8s.io/release/v1.30.14/bin/linux/amd64/kubectl

                            curl -fsSLo kubectl.sha256 \
                              https://dl.k8s.io/release/v1.30.14/bin/linux/amd64/kubectl.sha256

                            echo "$(cat kubectl.sha256)  kubectl" |
                              sha256sum --check

                            chmod 700 kubectl

                            ./kubectl version --client

                            IMAGE_REF="$(cat image-reference.txt | tr -d '\\r\\n')"

                            printf '%s\\n' "$IMAGE_REF" |
                              grep -Eq '^mashhood101/nodejs-jenkins-app@sha256:[a-f0-9]{64}$'

                            grep -F "image: $IMAGE_REF" \
                              rendered/production.yaml
                        '''
                    }
                }

                stage('Server-side Validation') {
                    steps {
                        sh '''
                            set -eu

                            ./kubectl apply \
                              --dry-run=server \
                              --validate=strict \
                              -f rendered/production.yaml
                        '''
                    }
                }

                stage('Deploy Application') {
                    steps {
                        sh '''
                            set -eu

                            LATEST_SHA="$(git ls-remote \
                              https://github.com/Mashhood03344/nodejs-jenkins-cicd.git \
                              refs/heads/main | cut -f1)"

                            test "$LATEST_SHA" = "$GIT_COMMIT"

                            ./kubectl apply \
                              -f rendered/production.yaml
                        '''
                    }
                }

                stage('Verify Rollout') {
                    steps {
                        sh '''
                            set -eu

                            ./kubectl rollout status \
                              deployment/"$APP_DEPLOYMENT" \
                              -n "$APP_NAMESPACE" \
                              --timeout=180s

                            EXPECTED="$(cat image-reference.txt | tr -d '\\r\\n')"

                            ACTUAL="$(./kubectl get deployment \
                              "$APP_DEPLOYMENT" \
                              -n "$APP_NAMESPACE" \
                              -o jsonpath='{.spec.template.spec.containers[0].image}')"

                            test "$ACTUAL" = "$EXPECTED"

                            ./kubectl get deployment,pods,svc \
                              -n "$APP_NAMESPACE" -o wide

                            echo "Deployment and immutable image verification passed"
                        '''
                    }
                }
            }
        }
    }

    post {
        success {
            echo 'Application CI/CD completed successfully.'
        }

        failure {
            echo 'Pipeline failed. Inspect the failed stage before retrying.'
        }

        always {
            echo "Pipeline execution completed: ${currentBuild.currentResult}"
        }
    }
}