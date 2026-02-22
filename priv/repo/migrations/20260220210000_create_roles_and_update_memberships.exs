defmodule ChatApp.Repo.Migrations.CreateRolesAndUpdateMemberships do
  use Ecto.Migration
  import Ecto.Query
  import Bitwise

  def up do
    # 1. Create roles table
    create table(:roles) do
      add :name, :string, null: false
      add :color, :string, null: false, default: "#dcddde"
      add :permissions, :integer, null: false, default: 0
      add :position, :integer, null: false, default: 0
      add :server_id, references(:servers, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:roles, [:server_id])
    create unique_index(:roles, [:server_id, :name])

    # 2. Add role_id to memberships (nullable initially for migration)
    alter table(:memberships) do
      add :role_id, references(:roles, on_delete: :restrict)
    end

    create index(:memberships, [:role_id])

    # 3. Flush to ensure tables exist before data migration
    flush()

    # 4. Seed default roles for all existing servers and update memberships
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    # Permissions bitfield values
    administrator = 16
    admin_perms = Bitwise.bor(Bitwise.bor(Bitwise.bor(1, 2), 4), 8)
    member_perms = 1

    servers = repo().all(from(s in "servers", select: s.id))

    for server_id <- servers do
      # Insert default roles and get their IDs
      {1, [owner_role_id]} =
        repo().insert_all(
          "roles",
          [
            %{
              name: "owner",
              color: "#f47fff",
              permissions: administrator,
              position: 0,
              server_id: server_id,
              inserted_at: now,
              updated_at: now
            }
          ],
          returning: [:id]
        )

      {1, [admin_role_id]} =
        repo().insert_all(
          "roles",
          [
            %{
              name: "admin",
              color: "#5865f2",
              permissions: admin_perms,
              position: 1,
              server_id: server_id,
              inserted_at: now,
              updated_at: now
            }
          ],
          returning: [:id]
        )

      {1, [member_role_id]} =
        repo().insert_all(
          "roles",
          [
            %{
              name: "member",
              color: "#dcddde",
              permissions: member_perms,
              position: 2,
              server_id: server_id,
              inserted_at: now,
              updated_at: now
            }
          ],
          returning: [:id]
        )

      # Update memberships to point to the correct role
      repo().query!(
        "UPDATE memberships SET role_id = $1 WHERE server_id = $2 AND role = 'owner'",
        [owner_role_id.id, server_id]
      )

      repo().query!(
        "UPDATE memberships SET role_id = $1 WHERE server_id = $2 AND role = 'admin'",
        [admin_role_id.id, server_id]
      )

      repo().query!(
        "UPDATE memberships SET role_id = $1 WHERE server_id = $2 AND role = 'member'",
        [member_role_id.id, server_id]
      )
    end

    # 5. Make role_id non-nullable now that all rows are populated
    alter table(:memberships) do
      modify :role_id, references(:roles, on_delete: :restrict),
        null: false,
        from: references(:roles, on_delete: :restrict)
    end

    # 6. Drop old role string column
    alter table(:memberships) do
      remove :role
    end
  end

  def down do
    # Add back the string role column
    alter table(:memberships) do
      add :role, :string, default: "member"
    end

    flush()

    # Populate role strings from role names
    repo().query!("""
    UPDATE memberships SET role = roles.name
    FROM roles WHERE memberships.role_id = roles.id
    """)

    # Drop role_id FK
    alter table(:memberships) do
      remove :role_id
    end

    # Drop roles table
    drop table(:roles)
  end
end
