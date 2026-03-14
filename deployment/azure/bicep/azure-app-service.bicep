//Azure App Service Deployment Configuration
// Alternative to Container Apps for simpler deployment

param webAppName string = 'bundestag-rag-api'
param location string = 'West Europe'
param skuName string = 'B1'
param skuCapacity int = 1

resource appServicePlan 'Microsoft.Web/serverfarms@2022-03-01' = {
  name: '${webAppName}-plan'
  location: location
  sku: {
    name: skuName
    capacity: skuCapacity
  }
  kind: 'linux'
  properties: {
    reserved: true
  }
}

resource webApp 'Microsoft.Web/sites@2022-03-01' = {
  name: webAppName
  location: location
  properties: {
    serverFarmId: appServicePlan.id
    siteConfig: {
      linuxFxVersion: 'DOCKER|bundestag-rag-api:latest'
      appSettings: [
        {
          name: 'WEBSITES_ENABLE_APP_SERVICE_STORAGE'
          value: 'false'
        }
        {
          name: 'DOCKER_REGISTRY_SERVER_URL'
          value: 'https://index.docker.io'
        }
        {
          name: 'STREAMLIT_SERVER_HEADLESS'
          value: 'true'
        }
        {
          name: 'STREAMLIT_SERVER_ENABLE_CORS'
          value: 'false'
        }
        {
          name: 'STREAMLIT_SERVER_ENABLE_XSRF_PROTECTION'
          value: 'false'
        }
        {
          name: 'STREAMLIT_SERVER_ADDRESS'
          value: '0.0.0.0'
        }
        {
          name: 'STREAMLIT_SERVER_PORT'
          value: '8501'
        }
      ]
    }
  }
}

output webAppUrl string = 'https://${webApp.properties.defaultHostName}'
output webAppName string = webApp.name
