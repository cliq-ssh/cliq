package db.migration

import org.flywaydb.core.api.migration.BaseJavaMigration
import org.flywaydb.core.api.migration.Context
import org.jooq.impl.DSL
import org.jooq.impl.QOM
import org.jooq.impl.SQLDataType
import org.jooq.tools.jdbc.JDBCUtils

class V1_0_0_0__Initial_schema : BaseJavaMigration() {
    override fun migrate(context: Context) {
        val dsl = DSL.using(context.connection, JDBCUtils.dialect(context.connection))

        dsl.createTable("users")
            .column("id", SQLDataType.BIGINT.identityMode(QOM.GenerationMode.ALWAYS).nullable(false))
            .column("oidc_sub", SQLDataType.CLOB)
            .column("srp_salt", SQLDataType.CLOB)
            .column("srp_verifier", SQLDataType.CLOB)
            .column("data_encryption_key", SQLDataType.CLOB)
            .column("email", SQLDataType.CLOB.nullable(false))
            .column("name", SQLDataType.CLOB.nullable(false))
            .column("locale", SQLDataType.CLOB.nullable(false))
            .column("key_rotation_token", SQLDataType.CLOB)
            .column("key_rotation_sent_at", SQLDataType.TIMESTAMPWITHTIMEZONE)
            .column("email_verification_token", SQLDataType.CLOB)
            .column("email_verification_sent_at", SQLDataType.TIMESTAMPWITHTIMEZONE)
            .column("email_verified_at", SQLDataType.TIMESTAMPWITHTIMEZONE)
            .column("created_at", SQLDataType.TIMESTAMPWITHTIMEZONE.nullable(false))
            .column("updated_at", SQLDataType.TIMESTAMPWITHTIMEZONE.nullable(false))
            .constraints(
                DSL.constraint("pk_users").primaryKey("id"),
                DSL.constraint("uk_users_oidc_sub").unique("oidc_sub"),
                DSL.constraint("uk_users_email").unique("email"),
                DSL.constraint("uk_users_email_email_verification_token").unique("email", "email_verification_token"),
                DSL.constraint("uk_users_email_key_rotation_token").unique("email", "key_rotation_token"),
            )
            .execute()

        dsl.createTable("auth_exchanges")
            .column("id", SQLDataType.BIGINT.identityMode(QOM.GenerationMode.ALWAYS).nullable(false))
            .column("user_id", SQLDataType.BIGINT.nullable(false))
            .column("exchange_code", SQLDataType.CLOB.nullable(false))
            .column("created_at", SQLDataType.TIMESTAMPWITHTIMEZONE.nullable(false))
            .column("expires_at", SQLDataType.TIMESTAMPWITHTIMEZONE.nullable(false))
            .constraints(
                DSL.constraint("pk_auth_exchanges").primaryKey("id"),
                DSL.constraint("fk_auth_exchanges_user_id")
                    .foreignKey("user_id")
                    .references("users", "id")
                    .onDeleteCascade(),
                DSL.constraint("uk_auth_exchanges_exchange_code").unique("exchange_code"),
            )
            .execute()

        dsl.createIndex("idx_auth_exchanges_exchange_code")
            .on("auth_exchanges", "exchange_code")
            .execute()

        dsl.createTable("oidc_callback_token")
            .column("id", SQLDataType.BIGINT.identityMode(QOM.GenerationMode.ALWAYS).nullable(false))
            .column("auth_exchange_id", SQLDataType.BIGINT.nullable(false))
            .column("oidc_session_id", SQLDataType.CLOB)
            .column("token", SQLDataType.CLOB.nullable(false))
            .column("created_at", SQLDataType.TIMESTAMPWITHTIMEZONE.nullable(false))
            .constraints(
                DSL.constraint("pk_oidc_callback_token").primaryKey("id"),
                DSL.constraint("fk_oidc_callback_token_auth_exchange_id")
                    .foreignKey("auth_exchange_id")
                    .references("auth_exchanges", "id")
                    .onDeleteCascade(),
                DSL.constraint("uk_oidc_callback_token_auth_exchange_id").unique("auth_exchange_id"),
                DSL.constraint("uk_oidc_callback_token_oidc_session_id").unique("oidc_session_id"),
                DSL.constraint("uk_oidc_callback_token_token").unique("token"),
            )
            .execute()

        dsl.createIndex("idx_oidc_callback_token_token")
            .on("oidc_callback_token", "token")
            .execute()

        dsl.createTable("sessions")
            .column("id", SQLDataType.BIGINT.identityMode(QOM.GenerationMode.ALWAYS).nullable(false))
            .column("oidc_session_id", SQLDataType.CLOB)
            .column("user_id", SQLDataType.BIGINT.nullable(false))
            .column("refresh_token", SQLDataType.CLOB.nullable(false))
            .column("name", SQLDataType.CLOB)
            .column("last_used_at", SQLDataType.TIMESTAMPWITHTIMEZONE)
            .column("expires_at", SQLDataType.TIMESTAMPWITHTIMEZONE.nullable(false))
            .column("created_at", SQLDataType.TIMESTAMPWITHTIMEZONE.nullable(false))
            .constraints(
                DSL.constraint("pk_sessions").primaryKey("id"),
                DSL.constraint("fk_sessions_user_id")
                    .foreignKey("user_id")
                    .references("users", "id")
                    .onDeleteCascade(),
                DSL.constraint("uk_sessions_oidc_session_id").unique("oidc_session_id"),
                DSL.constraint("uk_sessions_refresh_token").unique("refresh_token"),
            )
            .execute()

        dsl.createIndex("idx_sessions_user_id")
            .on("sessions", "user_id")
            .execute()
        dsl.createIndex("idx_sessions_oidc_session_id")
            .on("sessions", "oidc_session_id")
            .execute()
        dsl.createIndex("idx_sessions_refresh_token")
            .on("sessions", "refresh_token")
            .execute()

        dsl.createTable("vaults")
            .column("id", SQLDataType.UUID.nullable(false))
            .column("user_id", SQLDataType.BIGINT.nullable(false))
            .column("encrypted_config", SQLDataType.CLOB.nullable(false))
            .column("version", SQLDataType.CLOB.nullable(false))
            .column("created_at", SQLDataType.TIMESTAMPWITHTIMEZONE.nullable(false))
            .column("updated_at", SQLDataType.TIMESTAMPWITHTIMEZONE.nullable(false))
            .constraints(
                DSL.constraint("pk_vaults").primaryKey("id"),
                DSL.constraint("fk_vaults_user_id")
                    .foreignKey("user_id")
                    .references("users", "id")
                    .onDeleteCascade(),
            )
            .execute()

        dsl.createTable("preferences")
            .column("id", SQLDataType.BIGINT.identityMode(QOM.GenerationMode.ALWAYS).nullable(false))
            .column("user_id", SQLDataType.BIGINT.nullable(false))
            .column("encrypted_preferences", SQLDataType.CLOB.nullable(false))
            .column("version", SQLDataType.CLOB.nullable(false))
            .column("created_at", SQLDataType.TIMESTAMPWITHTIMEZONE.nullable(false))
            .column("updated_at", SQLDataType.TIMESTAMPWITHTIMEZONE.nullable(false))
            .constraints(
                DSL.constraint("pk_preferences").primaryKey("id"),
                DSL.constraint("fk_preferences_user_id")
                    .foreignKey("user_id")
                    .references("users", "id")
                    .onDeleteCascade(),
                DSL.constraint("uk_preferences_user_id").unique("user_id"),
            )
            .execute()
    }
}
