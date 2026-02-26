defmodule ChatApp.Repo.Migrations.AddModeratePermission do
  use Ecto.Migration

  # MODERATE = 1 <<< 5 = 32
  @moderate_bit 32

  def up do
    # Add MODERATE permission bit to existing admin roles
    execute("UPDATE roles SET permissions = permissions | #{@moderate_bit} WHERE name = 'admin'")
  end

  def down do
    # Remove MODERATE permission bit from admin roles
    execute("UPDATE roles SET permissions = permissions & ~#{@moderate_bit} WHERE name = 'admin'")
  end
end
