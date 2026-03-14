// Azure Container Apps deployment for Bundestag MCP + Chat server
// Uses Consumption plan with scale-to-zero for cost savings ($0 when idle)
// Managed identity for secure ACR pull (no admin credentials)

param appName string = 'bundestag-mcp-chat'
param location string = 'westeurope'
param containerImage string = 'bundestag-mcp-chat:latest'
param acrName string = 'acrbundestagrag'

// Environment variables (secrets should be set via Azure CLI after deployment)
param dipApiKey string = ''
@secure()
param openaiApiKey string = ''
param openaiModel string = 'gpt-5-mini'
param allowedOrigins string = ''  // Set to Container App FQDN after first deploy

// Tags for cost tracking and governance
var tags = {
  project: 'bundestag-rag'
  environment: 'production'
  managedBy: 'bicep'
}

resource logAnalytics 'Microsoft.OperationalInsights/workspaces@2022-10-01' = {
  name: '${appName}-logs'
  location: location
  tags: tags
  properties: {
    sku: { name: 'PerGB2018' }
    retentionInDays: 30
  }
}

resource containerAppEnv 'Microsoft.App/managedEnvironments@2023-05-01' = {
  name: '${appName}-env'
  location: location
  tags: tags
  properties: {
    appLogsConfiguration: {
      destination: 'log-analytics'
      logAnalyticsConfiguration: {
        customerId: logAnalytics.properties.customerId
        sharedKey: logAnalytics.listKeys().primarySharedKey
      }
    }
  }
}

resource containerApp 'Microsoft.App/containerApps@2023-05-01' = {
  name: appName
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    managedEnvironmentId: containerAppEnv.id
    configuration: {
      ingress: {
        external: true
        targetPort: 8000
        transport: 'auto'
        allowInsecure: false
      }
      registries: [
        {
          server: '${acrName}.azurecr.io'
          identity: 'system'
        }
      ]
      secrets: [
        { name: 'openai-api-key', value: openaiApiKey }
        { name: 'dip-api-key', value: dipApiKey }
      ]
    }
    template: {
      containers: [
        {
          name: appName
          image: '${acrName}.azurecr.io/${containerImage}'
          resources: {
            cpu: json('0.5')
            memory: '1Gi'
          }
          env: [
            { name: 'OPENAI_API_KEY', secretRef: 'openai-api-key' }
            { name: 'DIP_API_KEY', secretRef: 'dip-api-key' }
            { name: 'BUNDESTAG_API_KEY', secretRef: 'dip-api-key' }
            { name: 'OPENAI_MODEL', value: openaiModel }
            { name: 'ALLOWED_ORIGINS', value: allowedOrigins }
          ]
          probes: [
            {
              type: 'Liveness'
              httpGet: {
                path: '/health'
                port: 8000
              }
              periodSeconds: 30
              failureThreshold: 3
            }
            {
              type: 'Readiness'
              httpGet: {
                path: '/health'
                port: 8000
              }
              initialDelaySeconds: 5
              periodSeconds: 10
            }
          ]
        }
      ]
      scale: {
        minReplicas: 0
        maxReplicas: 3
        rules: [
          {
            name: 'http-scaling'
            http: {
              metadata: {
                concurrentRequests: '20'
              }
            }
          }
        ]
      }
    }
  }
}

// Grant AcrPull role to the Container App's managed identity
resource acr 'Microsoft.ContainerRegistry/registries@2023-07-01' existing = {
  name: acrName
}

resource acrPullRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(containerApp.id, acr.id, 'acrpull')
  scope: acr
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '7f951dda-4ed3-4680-a7ca-43fe172d538d')
    principalId: containerApp.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

output appUrl string = 'https://${containerApp.properties.configuration.ingress.fqdn}'
output appName string = containerApp.name
output mcpEndpoint string = 'https://${containerApp.properties.configuration.ingress.fqdn}/mcp'
output chatEndpoint string = 'https://${containerApp.properties.configuration.ingress.fqdn}/'
output principalId string = containerApp.identity.principalId
