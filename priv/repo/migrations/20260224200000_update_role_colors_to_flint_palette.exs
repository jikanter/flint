defmodule ChatApp.Repo.Migrations.UpdateRoleColorsToFlintPalette do
  use Ecto.Migration

  def up do
    # Update old Discord-era role colors to Flint brand palette
    # owner: #dcddde/#f47fff -> #E8613C (ember orange)
    # admin: #5865f2 (blurple) -> #D4A574 (warm tan)
    # member: #dcddde -> #F5EDE6 (warm cream)

    execute "UPDATE roles SET color = '#E8613C' WHERE name = 'owner' AND color IN ('#dcddde', '#f47fff')"
    execute "UPDATE roles SET color = '#D4A574' WHERE name = 'admin' AND color = '#5865f2'"
    execute "UPDATE roles SET color = '#F5EDE6' WHERE name = 'member' AND color = '#dcddde'"

    # Also update the column default
    alter table(:roles) do
      modify :color, :string, null: false, default: "#F5EDE6"
    end
  end

  def down do
    execute "UPDATE roles SET color = '#E8613C' WHERE name = 'owner' AND color = '#E8613C'"
    execute "UPDATE roles SET color = '#5865f2' WHERE name = 'admin' AND color = '#D4A574'"
    execute "UPDATE roles SET color = '#dcddde' WHERE name = 'member' AND color = '#F5EDE6'"

    alter table(:roles) do
      modify :color, :string, null: false, default: "#dcddde"
    end
  end
end
