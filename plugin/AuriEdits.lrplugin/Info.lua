return {
  LrSdkVersion = 13.0,
  LrSdkMinimumVersion = 10.0,
  LrToolkitIdentifier = 'com.auri.edits',
  LrPluginName = 'Auri Edits',
  LrPluginInfoUrl = 'https://aurimemorias.com.br',
  LrPluginInfoProvider = 'PluginInfo.lua',

  -- Biblioteca > Extras de plug-in
  LrLibraryMenuItems = {
    { title = 'Auri Edits…', file = 'Painel.lua' },
    { title = 'Preparar fotos', file = 'Analisar.lua' },
    { title = 'Preparar selecionadas', file = 'AnalisarSelecionadas.lua' },
    { title = 'Propagar…', file = 'Propagar.lua' },
  },
  -- Arquivo > Extras de plug-in
  LrExportMenuItems = {
    { title = 'Auri Edits…', file = 'Painel.lua' },
    { title = 'Preparar fotos', file = 'Analisar.lua' },
    { title = 'Preparar selecionadas', file = 'AnalisarSelecionadas.lua' },
    { title = 'Propagar…', file = 'Propagar.lua' },
  },

  VERSION = { major = 1, minor = 0, revision = 1 },
}
