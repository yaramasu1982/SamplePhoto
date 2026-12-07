@infra
Feature: PostgreSQL connection
  Needs PostgreSQL (locally: podman compose up -d). Run with: ./gradlew test -Dkarate.tags=@infra

  Scenario: the database answers a query
    * def DbClient = Java.type('karate.support.DbClient')
    * def database = new DbClient(db)
    * def rows = database.query('select current_database() as name, 1 as ok')
    * match rows == [{ name: '#string', ok: 1 }]
