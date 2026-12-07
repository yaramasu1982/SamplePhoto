package karate.support;

import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.ResultSetMetaData;
import java.sql.SQLException;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Runs SQL against PostgreSQL from a feature file, using the {@code db} config:
 *
 * <pre>
 * * def DbClient = Java.type('karate.support.DbClient')
 * * def database = new DbClient(db)
 * * def rows = database.waitForRows('select * from processed_message where message_id = ?', [id], db.pollTimeoutMs)
 * </pre>
 *
 * Each call opens and closes its own connection, so a test never holds a connection open.
 */
public class DbClient {

    private final String url;
    private final String username;
    private final String password;

    public DbClient(Map<String, Object> dbConfig) {
        this.url = KafkaConfig.text(dbConfig, "url");
        this.username = KafkaConfig.text(dbConfig, "username");
        this.password = KafkaConfig.text(dbConfig, "password");
        if (url == null) {
            throw new IllegalArgumentException("db.url is not set (DB_URL)");
        }
    }

    public List<Map<String, Object>> query(String sql) {
        return query(sql, List.of());
    }

    public List<Map<String, Object>> query(String sql, List<Object> params) {
        try (Connection c = connect(); PreparedStatement ps = prepare(c, sql, params);
                ResultSet rs = ps.executeQuery()) {
            ResultSetMetaData md = rs.getMetaData();
            List<Map<String, Object>> rows = new ArrayList<>();
            while (rs.next()) {
                Map<String, Object> row = new LinkedHashMap<>();
                for (int i = 1; i <= md.getColumnCount(); i++) {
                    Object v = rs.getObject(i);
                    // dates, UUIDs and the like as text, so feature files can match them
                    row.put(md.getColumnLabel(i), v == null || v instanceof Number || v instanceof Boolean
                            || v instanceof String ? v : v.toString());
                }
                rows.add(row);
            }
            return rows;
        } catch (SQLException e) {
            throw new IllegalStateException("query failed: " + sql + ": " + e.getMessage(), e);
        }
    }

    /** For setting up and cleaning test data, where the environment allows it (requirements DB-10). */
    public int update(String sql, List<Object> params) {
        try (Connection c = connect(); PreparedStatement ps = prepare(c, sql, params)) {
            return ps.executeUpdate();
        } catch (SQLException e) {
            throw new IllegalStateException("update failed: " + sql + ": " + e.getMessage(), e);
        }
    }

    /** Repeats the query until it returns at least one row. Fails if none appear in time. */
    public List<Map<String, Object>> waitForRows(String sql, List<Object> params, long timeoutMs) {
        long deadline = System.currentTimeMillis() + timeoutMs;
        while (true) {
            List<Map<String, Object>> rows = query(sql, params);
            if (!rows.isEmpty()) {
                return rows;
            }
            if (System.currentTimeMillis() >= deadline) {
                throw new AssertionError("no rows within " + timeoutMs + " ms for: " + sql + " " + params);
            }
            try {
                Thread.sleep(500);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                throw new IllegalStateException(e);
            }
        }
    }

    private Connection connect() throws SQLException {
        return DriverManager.getConnection(url, username, password);
    }

    private static PreparedStatement prepare(Connection c, String sql, List<Object> params) throws SQLException {
        PreparedStatement ps = c.prepareStatement(sql);
        for (int i = 0; i < params.size(); i++) {
            ps.setObject(i + 1, params.get(i));
        }
        return ps;
    }
}
