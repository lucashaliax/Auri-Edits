return {
  LrSdkVersion = 13.0,
  LrSdkMinimumVersion = 10.0,
  LrToolkitIdentifier = 'com.auri.edits',
  LrPluginName = 'Auri Edits',
  LrPluginInfoUrl = 'https://auri.com.br',
  LrPluginInfoProvider = 'PluginInfo.lua',

  LrLibraryMenuItems = {
    { title = 'Auri Edits…', file = 'Painel.lua' },
    { title = '1. Analisar fotos (antes de editar)…', file = 'Analisar.lua' },
    { title = '2. Propagar edições das âncoras…', file = 'Propagar.lua' },
    { title = 'Calibrar câmera…', file = 'CalibrarCamera.lua' },
  },
  LrExportMenuItems = {
    { title = 'Auri Edits…', file = 'Painel.lua' },
    { title = 'Auri Edits: analisar fotos (antes de editar)…', file = 'Analisar.lua' },
    { title = 'Auri Edits: propagar edições das âncoras…', file = 'Propagar.lua' },
    { title = 'Auri Edits: calibrar câmera…', file = 'CalibrarCamera.lua' },
  },

  VERSION = { major = 0, minor = 4, revision = 0 },
}
