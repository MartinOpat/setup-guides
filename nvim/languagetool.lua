return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        ltex = {
          settings = {
            ltex = {
              checkFrequency = "save",
              languageToolHttpServerUri = "http://localhost:8081/v2",
              language = "en-GB",
              additionalRules = {
                enablePickyRules = true,
              },
            },
          },
        },
      },
    },
  },
}
