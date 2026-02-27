defmodule ChatApp.Notifications.WebPushTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Notifications
  import ChatApp.AccountsFixtures

  describe "web push subscriptions" do
    setup do
      user = user_fixture()
      %{user: user}
    end

    test "register_web_push/2 creates a subscription", %{user: user} do
      attrs = %{
        endpoint: "https://push.example.com/sub/#{System.unique_integer([:positive])}",
        p256dh: "test-p256dh-key",
        auth: "test-auth-key",
        user_agent: "Mozilla/5.0"
      }

      assert {:ok, sub} = Notifications.register_web_push(user.id, attrs)
      assert sub.endpoint == attrs.endpoint
      assert sub.user_id == user.id
    end

    test "register_web_push/2 upserts on same endpoint", %{user: user} do
      endpoint = "https://push.example.com/sub/#{System.unique_integer([:positive])}"

      attrs = %{endpoint: endpoint, p256dh: "key1", auth: "auth1"}
      assert {:ok, sub1} = Notifications.register_web_push(user.id, attrs)

      attrs2 = %{endpoint: endpoint, p256dh: "key2", auth: "auth2"}
      assert {:ok, sub2} = Notifications.register_web_push(user.id, attrs2)

      assert sub1.id == sub2.id
      assert sub2.p256dh == "key2"
    end

    test "list_web_push_subscriptions/1 returns user subscriptions", %{user: user} do
      for i <- 1..3 do
        Notifications.register_web_push(user.id, %{
          endpoint: "https://push.example.com/sub/#{i}",
          p256dh: "key#{i}",
          auth: "auth#{i}"
        })
      end

      subs = Notifications.list_web_push_subscriptions(user.id)
      assert length(subs) == 3
    end

    test "unregister_web_push/1 removes subscription by endpoint", %{user: user} do
      endpoint = "https://push.example.com/sub/del-#{System.unique_integer([:positive])}"

      {:ok, _sub} =
        Notifications.register_web_push(user.id, %{
          endpoint: endpoint,
          p256dh: "key",
          auth: "auth"
        })

      assert {:ok, 1} = Notifications.unregister_web_push(endpoint)
      assert Notifications.list_web_push_subscriptions(user.id) == []
    end
  end
end
