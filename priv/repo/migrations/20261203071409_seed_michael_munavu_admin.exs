defmodule Sla.Repo.Migrations.SeedMichaelMunavuAdmin do
  use Ecto.Migration

  # Creates Michael's admin account in every environment. Skipped if the email
  # already exists, so it never overwrites a real password.
  #
  # The password is set here directly because it is shorter than the 12
  # characters the sign-in forms require. Change it after first sign-in.
  @email "michaelmunavu83@gmail.com"
  @password "123456"

  def up do
    now = DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_naive()

    execute(fn ->
      repo().query!(
        """
        INSERT INTO users (email, name, role, active, hashed_password, confirmed_at, inserted_at, updated_at)
        VALUES ($1, $2, 'admin', true, $3, $4, $4, $4)
        ON CONFLICT (email) DO NOTHING
        """,
        [@email, "Michael Munavu", Bcrypt.hash_pwd_salt(@password), now]
      )
    end)
  end

  # Leaves the account in place: by then it may own matters, documents and time.
  def down, do: :ok
end
