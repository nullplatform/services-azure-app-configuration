{
  "name": "Connect",
  "slug": "connect",
  "unique": true,
  "assignable_to": "any",
  "use_default_actions": true,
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
        "access": {
          "type": "string",
          "title": "Access",
          "description": "What the application can do on the store. read: App Configuration Data Reader. read_write: App Configuration Data Owner, to also write key-values and feature flags. Granted to the managed identity of each scope the link covers (needs scopes with IAM.MODE azure and IAM.IDENTITY scope)",
          "enum": ["read", "read_write"],
          "default": "read",
          "editableOn": ["create"],
          "visibleOn": ["create", "read"],
          "order": 0
        },
        "appconfig_endpoint": {
          "type": "string",
          "title": "Endpoint",
          "description": "https://<store>.azconfig.io, exported as <SERVICE_SLUG>_APPCONFIG_ENDPOINT",
          "export": true,
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 1
        },
        "appconfig_store_name": {
          "type": "string",
          "title": "Store",
          "description": "Name of the store, exported as <SERVICE_SLUG>_APPCONFIG_STORE_NAME",
          "export": true,
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 2
        },
        "appconfig_identities": {
          "type": "array",
          "title": "Granted identities",
          "description": "Managed identities this link granted a data role to ({name, principal_id, resource_id}); not exported",
          "items": {
            "type": "object"
          },
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 3
        }
      }
    },
    "values": {}
  }
}
