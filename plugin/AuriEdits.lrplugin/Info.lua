return {
  LrSdkVersion = 13.0,
  LrSdkMinimumVersion = 10.0,
  LrToolkitIdentifier = 'com.auri.edits',
  LrPluginName = 'Auri Edits',
  LrPluginInfoUrl = 'https://github.com/lucashaliax/Auri-Edits',
  LrPluginInfoProvider = 'PluginInfo.lua',

  -- Os menus seguem o idioma do Lightroom: português em TranslatedStrings_pt.txt.
  -- Biblioteca > Extras de plug-in
  LrLibraryMenuItems = {
    { title = 'Auri Edits…', file = 'Painel.lua' },
    { title = LOC '$$$/AuriEdits/Menu/Prepare=Prepare photos', file = 'Analisar.lua' },
    { title = LOC '$$$/AuriEdits/Menu/PrepareSelected=Prepare selected', file = 'AnalisarSelecionadas.lua' },
    { title = LOC '$$$/AuriEdits/Menu/Propagate=Propagate…', file = 'Propagar.lua' },
  },
  -- Arquivo > Extras de plug-in
  LrExportMenuItems = {
    { title = 'Auri Edits…', file = 'Painel.lua' },
    { title = LOC '$$$/AuriEdits/Menu/Prepare=Prepare photos', file = 'Analisar.lua' },
    { title = LOC '$$$/AuriEdits/Menu/PrepareSelected=Prepare selected', file = 'AnalisarSelecionadas.lua' },
    { title = LOC '$$$/AuriEdits/Menu/Propagate=Propagate…', file = 'Propagar.lua' },
  },

  VERSION = { major = 1, minor = 3, revision = 0 },
}
