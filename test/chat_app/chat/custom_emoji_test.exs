defmodule ChatApp.Chat.CustomEmojiTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Chat
  alias ChatApp.Chat.CustomEmoji

  import ChatApp.ChatFixtures

  setup do
    {server, user} = server_fixture()
    %{server: server, user: user}
  end

  describe "CustomEmoji changeset" do
    test "valid with proper attributes", %{server: server, user: user} do
      attrs = %{
        name: "fire",
        image_path: "/uploads/emoji/fire.png",
        server_id: server.id,
        uploaded_by: user.id
      }

      changeset = CustomEmoji.changeset(%CustomEmoji{}, attrs)
      assert changeset.valid?
    end

    test "requires name" do
      changeset = CustomEmoji.changeset(%CustomEmoji{}, %{image_path: "/img.png", server_id: 1})
      assert %{name: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires image_path" do
      changeset = CustomEmoji.changeset(%CustomEmoji{}, %{name: "fire", server_id: 1})
      assert %{image_path: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires server_id" do
      changeset = CustomEmoji.changeset(%CustomEmoji{}, %{name: "fire", image_path: "/img.png"})
      assert %{server_id: ["can't be blank"]} = errors_on(changeset)
    end

    test "validates name format - only alphanumeric and underscores" do
      changeset =
        CustomEmoji.changeset(%CustomEmoji{}, %{
          name: "bad-name!",
          image_path: "/img.png",
          server_id: 1
        })

      assert %{name: ["only letters, numbers, and underscores"]} = errors_on(changeset)
    end

    test "validates name minimum length" do
      changeset =
        CustomEmoji.changeset(%CustomEmoji{}, %{
          name: "a",
          image_path: "/img.png",
          server_id: 1
        })

      assert %{name: [msg]} = errors_on(changeset)
      assert msg =~ "at least"
    end

    test "validates name maximum length" do
      changeset =
        CustomEmoji.changeset(%CustomEmoji{}, %{
          name: String.duplicate("a", 33),
          image_path: "/img.png",
          server_id: 1
        })

      assert %{name: [msg]} = errors_on(changeset)
      assert msg =~ "at most"
    end

    test "accepts valid name formats" do
      for name <- ["fire", "cool_cat", "emoji123", "A_B_C"] do
        changeset =
          CustomEmoji.changeset(%CustomEmoji{}, %{
            name: name,
            image_path: "/img.png",
            server_id: 1
          })

        assert changeset.valid?, "Expected #{name} to be valid"
      end
    end
  end

  describe "create_custom_emoji/1" do
    test "creates emoji with valid attributes", %{server: server, user: user} do
      attrs = %{
        name: "rocket",
        image_path: "/uploads/emoji/rocket.png",
        server_id: server.id,
        uploaded_by: user.id
      }

      assert {:ok, emoji} = Chat.create_custom_emoji(attrs)
      assert emoji.name == "rocket"
      assert emoji.image_path == "/uploads/emoji/rocket.png"
      assert emoji.server_id == server.id
    end

    test "rejects duplicate name in same server", %{server: server, user: user} do
      attrs = %{
        name: "dupe",
        image_path: "/uploads/emoji/dupe.png",
        server_id: server.id,
        uploaded_by: user.id
      }

      assert {:ok, _} = Chat.create_custom_emoji(attrs)
      assert {:error, changeset} = Chat.create_custom_emoji(attrs)
      assert %{server_id: _} = errors_on(changeset)
    end

    test "allows same name in different servers", %{user: user} do
      {server2, _} = server_fixture(user, %{name: "Other Server"})

      attrs1 = %{
        name: "wave",
        image_path: "/img1.png",
        server_id: elem(server_fixture(user), 0).id,
        uploaded_by: user.id
      }

      attrs2 = %{
        name: "wave",
        image_path: "/img2.png",
        server_id: server2.id,
        uploaded_by: user.id
      }

      assert {:ok, _} = Chat.create_custom_emoji(attrs1)
      assert {:ok, _} = Chat.create_custom_emoji(attrs2)
    end
  end

  describe "list_custom_emojis/1" do
    test "returns emojis for a server ordered by name", %{server: server, user: user} do
      custom_emoji_fixture(server, user, %{name: "zebra"})
      custom_emoji_fixture(server, user, %{name: "alpha"})
      custom_emoji_fixture(server, user, %{name: "middle"})

      emojis = Chat.list_custom_emojis(server.id)
      names = Enum.map(emojis, & &1.name)
      assert names == ["alpha", "middle", "zebra"]
    end

    test "returns empty list for server with no emojis" do
      {server, _} = server_fixture()
      assert Chat.list_custom_emojis(server.id) == []
    end

    test "does not return emojis from other servers", %{server: server, user: user} do
      custom_emoji_fixture(server, user, %{name: "mine"})
      {other_server, other_user} = server_fixture()
      custom_emoji_fixture(other_server, other_user, %{name: "theirs"})

      emojis = Chat.list_custom_emojis(server.id)
      assert length(emojis) == 1
      assert hd(emojis).name == "mine"
    end
  end

  describe "get_custom_emoji!/1" do
    test "returns emoji by id", %{server: server, user: user} do
      emoji = custom_emoji_fixture(server, user)
      fetched = Chat.get_custom_emoji!(emoji.id)
      assert fetched.id == emoji.id
      assert fetched.name == emoji.name
    end

    test "raises for non-existent id" do
      assert_raise Ecto.NoResultsError, fn ->
        Chat.get_custom_emoji!(-1)
      end
    end
  end

  describe "delete_custom_emoji/1" do
    test "deletes the emoji", %{server: server, user: user} do
      emoji = custom_emoji_fixture(server, user)
      assert {:ok, _} = Chat.delete_custom_emoji(emoji)
      assert Chat.list_custom_emojis(server.id) == []
    end
  end
end
