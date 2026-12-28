{ ... }:
{
  flake.homeModules.radicle =
    { ... }:
    {
      programs.radicle = {
        enable = true;
        settings.node.alias = "halleyscomet41";
      };
    };
}
