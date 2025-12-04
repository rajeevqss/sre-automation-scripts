pipeline {
    agent any
    
    environment {
        DOCKER_REGISTRY = 'your-registry.com'
        IMAGE_NAME = 'sre-app'
        KUBECONFIG = credentials('kubeconfig')
        SLACK_CHANNEL = '#sre-deployments'
    }
    
    parameters {
        choice(
            name: 'DEPLOY_ENV',
            choices: ['staging', 'production'],
            description: 'Environment to deploy to'
        )
        booleanParam(
            name: 'SKIP_TESTS',
            defaultValue: false,
            description: 'Skip test execution'
        )
        string(
            name: 'IMAGE_TAG',
            defaultValue: 'latest',
            description: 'Docker image tag to deploy'
        )
    }
    
    triggers {
        pollSCM('H/5 * * * *')  // Poll every 5 minutes
        cron('H 2 * * *')       // Nightly builds
    }
    
    stages {
        stage('Checkout') {
            steps {
                checkout scm
                script {
                    env.GIT_COMMIT_SHORT = sh(
                        script: 'git rev-parse --short HEAD',
                        returnStdout: true
                    ).trim()
                    env.BUILD_VERSION = "${env.BUILD_NUMBER}-${env.GIT_COMMIT_SHORT}"
                }
            }
        }
        
        stage('Security Scan') {
            parallel {
                stage('Secret Scan') {
                    steps {
                        script {
                            sh '''
                                # Install GitLeaks
                                wget https://github.com/gitleaks/gitleaks/releases/download/v8.18.0/gitleaks_8.18.0_linux_x64.tar.gz
                                tar -xzf gitleaks_8.18.0_linux_x64.tar.gz
                                ./gitleaks detect --source . --verbose --report-format json --report-path gitleaks-report.json
                            '''
                        }
                        publishHTML([
                            allowMissing: false,
                            alwaysLinkToLastBuild: true,
                            keepAll: true,
                            reportDir: '.',
                            reportFiles: 'gitleaks-report.json',
                            reportName: 'GitLeaks Security Report'
                        ])
                    }
                }
                
                stage('Vulnerability Scan') {
                    steps {
                        script {
                            sh '''
                                # Install and run Trivy
                                curl -sfL https://raw.githubusercontent.com/aquasecurity/trivy/main/contrib/install.sh | sh -s -- -b /usr/local/bin
                                trivy fs --format json --output trivy-report.json .
                            '''
                        }
                        publishHTML([
                            allowMissing: false,
                            alwaysLinkToLastBuild: true,
                            keepAll: true,
                            reportDir: '.',
                            reportFiles: 'trivy-report.json',
                            reportName: 'Trivy Vulnerability Report'
                        ])
                    }
                }
            }
        }
        
        stage('Code Quality') {
            parallel {
                stage('Lint Shell Scripts') {
                    steps {
                        sh '''
                            # Install shellcheck
                            apt-get update && apt-get install -y shellcheck
                            find . -name "*.sh" -exec shellcheck {} \\; > shellcheck-results.txt || true
                        '''
                        publishHTML([
                            allowMissing: true,
                            alwaysLinkToLastBuild: true,
                            keepAll: true,
                            reportDir: '.',
                            reportFiles: 'shellcheck-results.txt',
                            reportName: 'ShellCheck Report'
                        ])
                    }
                }
                
                stage('Lint YAML') {
                    steps {
                        sh '''
                            pip install yamllint
                            yamllint . > yamllint-results.txt || true
                        '''
                    }
                }
                
                stage('Terraform Validation') {
                    steps {
                        script {
                            if (fileExists('*.tf')) {
                                sh '''
                                    terraform fmt -check=true
                                    terraform validate
                                '''
                            }
                        }
                    }
                }
            }
        }
        
        stage('Test') {
            when {
                not { params.SKIP_TESTS }
            }
            parallel {
                stage('Unit Tests') {
                    steps {
                        sh '''
                            pip install -r requirements.txt
                            python -m pytest tests/unit/ --junitxml=unit-test-results.xml
                        '''
                        junit 'unit-test-results.xml'
                    }
                }
                
                stage('Integration Tests') {
                    steps {
                        sh '''
                            python -m pytest tests/integration/ --junitxml=integration-test-results.xml
                        '''
                        junit 'integration-test-results.xml'
                    }
                }
                
                stage('Load Tests') {
                    when {
                        branch 'main'
                    }
                    steps {
                        sh '''
                            # Run load tests using locust or k6
                            k6 run tests/load/load-test.js --out json=load-test-results.json
                        '''
                    }
                }
            }
        }
        
        stage('Build') {
            steps {
                script {
                    def image = docker.build("${DOCKER_REGISTRY}/${IMAGE_NAME}:${BUILD_VERSION}")
                    
                    // Multi-stage build with security scanning
                    sh """
                        docker build --target security-scan -t ${IMAGE_NAME}:security-scan .
                        docker run --rm -v /var/run/docker.sock:/var/run/docker.sock \\
                            aquasec/trivy:latest image ${IMAGE_NAME}:security-scan
                    """
                    
                    // Push to registry
                    docker.withRegistry("https://${DOCKER_REGISTRY}", 'docker-registry-creds') {
                        image.push()
                        image.push('latest')
                    }
                }
            }
        }
        
        stage('Deploy to Staging') {
            when {
                anyOf {
                    branch 'main'
                    branch 'develop'
                }
            }
            steps {
                script {
                    sh """
                        helm upgrade --install ${IMAGE_NAME}-staging ./helm-chart \\
                            --namespace staging \\
                            --set image.repository=${DOCKER_REGISTRY}/${IMAGE_NAME} \\
                            --set image.tag=${BUILD_VERSION} \\
                            --set environment=staging \\
                            --wait --timeout=600s
                    """
                    
                    // Health checks
                    sh '''
                        kubectl wait --for=condition=available deployment/${IMAGE_NAME} -n staging --timeout=300s
                        kubectl get pods -n staging
                    '''
                    
                    // Smoke tests
                    sh '''
                        curl -f http://staging.example.com/health || exit 1
                        echo "✅ Staging deployment successful"
                    '''
                }
            }
        }
        
        stage('Deploy to Production') {
            when {
                allOf {
                    branch 'main'
                    equals expected: 'production', actual: params.DEPLOY_ENV
                }
            }
            steps {
                input message: 'Deploy to Production?', ok: 'Deploy',
                      submitterParameter: 'DEPLOYER'
                      
                script {
                    // Blue-Green Deployment
                    sh """
                        # Deploy to blue environment
                        helm upgrade --install ${IMAGE_NAME}-blue ./helm-chart \\
                            --namespace production \\
                            --set image.repository=${DOCKER_REGISTRY}/${IMAGE_NAME} \\
                            --set image.tag=${BUILD_VERSION} \\
                            --set environment=production \\
                            --set deployment.color=blue \\
                            --wait --timeout=600s
                        
                        # Health checks
                        kubectl wait --for=condition=available deployment/${IMAGE_NAME}-blue -n production --timeout=300s
                        
                        # Switch traffic (update service selector)
                        kubectl patch service ${IMAGE_NAME} -n production -p '{"spec":{"selector":{"color":"blue"}}}'
                        
                        # Verify deployment
                        curl -f http://app.example.com/health
                        
                        # Clean up old green deployment after successful switch
                        kubectl delete deployment ${IMAGE_NAME}-green -n production --ignore-not-found=true
                    """
                }
            }
        }
    }
    
    post {
        always {
            // Archive artifacts
            archiveArtifacts artifacts: '**/*-report.json, **/*-results.xml', allowEmptyArchive: true
            
            // Clean workspace
            cleanWs()
        }
        
        success {
            slackSend(
                channel: env.SLACK_CHANNEL,
                color: 'good',
                message: """✅ Pipeline Success!
                |Branch: ${env.BRANCH_NAME}
                |Build: ${env.BUILD_NUMBER}
                |Commit: ${env.GIT_COMMIT_SHORT}
                |Deployer: ${env.DEPLOYER ?: 'Auto'}
                |Duration: ${currentBuild.durationString}""".stripMargin()
            )
        }
        
        failure {
            slackSend(
                channel: env.SLACK_CHANNEL,
                color: 'danger',
                message: """❌ Pipeline Failed!
                |Branch: ${env.BRANCH_NAME}
                |Build: ${env.BUILD_NUMBER}
                |Commit: ${env.GIT_COMMIT_SHORT}
                |Stage: ${env.STAGE_NAME}
                |Duration: ${currentBuild.durationString}""".stripMargin()
            )
        }
        
        unstable {
            slackSend(
                channel: env.SLACK_CHANNEL,
                color: 'warning',
                message: """⚠️  Pipeline Unstable!
                |Branch: ${env.BRANCH_NAME}
                |Build: ${env.BUILD_NUMBER}
                |Some tests may have failed.""".stripMargin()
            )
        }
    }
}