{
  "name": "Azure App Configuration",
  "slug": "azure-app-configuration",
  "type": "dependency",
  "unique": false,
  "assignable_to": "any",
  "use_default_actions": true,
  "available_actions": [],
  "available_links": ["connect"],
  "selectors": {
    "category": "Configuration",
    "imported": false,
    "provider": "Azure",
    "sub_category": "Feature Flags & Settings"
  },
  "attributes": {
    "schema": {
      "type": "object",
      "$schema": "http://json-schema.org/draft-07/schema#",
      "required": [],
      "properties": {
        "public_network_access": {
          "type": "string",
          "title": "Public network access",
          "description": "Whether the store is reachable from public networks. Applications always sign in with Microsoft Entra ID: the store has no access keys",
          "enum": ["Enabled", "Disabled"],
          "default": "Enabled",
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 1
        },
        "store_name": {
          "type": "string",
          "title": "Store",
          "description": "<service slug>-<first 8 characters of the service id>",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 2
        },
        "endpoint": {
          "type": "string",
          "title": "Endpoint",
          "description": "https://<store>.azconfig.io",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 3
        },
        "sku": {
          "type": "string",
          "title": "Plan",
          "description": "Set by the platform from the service's environment, at creation",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 4
        },
        "environment": {
          "type": "string",
          "title": "Environment",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 5
        },
        "resource_group_name": {
          "type": "string",
          "title": "Resource group",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 6
        },
        "location": {
          "type": "string",
          "title": "Region",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 7
        }
      }
    },
    "values": {
      "public_network_access": "Enabled"
    }
  }
}
