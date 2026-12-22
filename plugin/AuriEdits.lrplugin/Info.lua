return {
  LrSdkVersion = 13.0,
  LrSdkMinimumVersion = 10.0,
  LrToolkitIdentifier = 'com.auri.edits',
  LrPluginName = 'Auri Edits',
  LrPluginInfoUrl = 'https://auri.com.br',
  LrPluginInfoProvider = 'PluginInfo.lua',

  -- Biblioteca > Extras de plug-in
  LrLibraryMenuItems = {
    { title = 'Auri Edits…', file = 'Painel.lua' },
    { title = 'Analisar', file = 'Analisar.lua' },
    { title = 'Analisar selecionadas', file = 'AnalisarSelecionadas.lua' },
    { title = 'Propagar…', file = 'Propagar.lua' },
  },
  -- Arquivo > Extras de plug-in
  LrExportMenuItems = {
    { title = 'Auri Edits…', file = 'Painel.lua' },
    { title = 'Analisar', file = 'Analisar.lua' },
    { title = 'Analisar selecionadas', file = 'AnalisarSelecionadas.lua' },
    { title = 'Propagar…', file = 'Propagar.lua' },
  },

  VERSION = { major = 0, minor = 6, revision = 13 },
}
