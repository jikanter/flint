defmodule ChatApp.Repo.Migrations.AddSearchVectorToMessages do
  use Ecto.Migration

  def up do
    # Add tsvector column
    execute "ALTER TABLE messages ADD COLUMN search_vector tsvector"

    # Create GIN index for fast full-text search
    execute "CREATE INDEX messages_search_vector_idx ON messages USING GIN(search_vector)"

    # Create trigger to auto-update search_vector on insert/update
    execute """
    CREATE OR REPLACE FUNCTION messages_search_vector_update() RETURNS trigger AS $$
    BEGIN
      NEW.search_vector := to_tsvector('english', COALESCE(NEW.content, ''));
      RETURN NEW;
    END;
    $$ LANGUAGE plpgsql;
    """

    execute """
    CREATE TRIGGER messages_search_vector_trigger
    BEFORE INSERT OR UPDATE OF content ON messages
    FOR EACH ROW EXECUTE FUNCTION messages_search_vector_update();
    """

    # Backfill existing messages
    execute "UPDATE messages SET search_vector = to_tsvector('english', COALESCE(content, ''))"
  end

  def down do
    execute "DROP TRIGGER IF EXISTS messages_search_vector_trigger ON messages"
    execute "DROP FUNCTION IF EXISTS messages_search_vector_update()"
    execute "DROP INDEX IF EXISTS messages_search_vector_idx"
    execute "ALTER TABLE messages DROP COLUMN IF EXISTS search_vector"
  end
end
