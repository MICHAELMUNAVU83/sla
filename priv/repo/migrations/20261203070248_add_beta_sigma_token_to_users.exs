defmodule Sla.Repo.Migrations.AddBetaSigmaTokenToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      # The person's Beta Sigma API token, encrypted (see Sla.BetaSigma).
      add :beta_sigma_token, :binary
      add :beta_sigma_connected_at, :utc_datetime
    end
  end
end
