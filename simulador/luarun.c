#include <dlfcn.h>
#include <stdio.h>
typedef void L; 
int main(int c,char**v){
 void*h=dlopen("/Applications/Adobe Lightroom Classic/Adobe Lightroom Classic.app/Contents/Frameworks/AgKernel.framework/AgKernel",RTLD_NOW);
 if(!h){puts(dlerror());return 2;}
 L*(*ns)(void)=dlsym(h,"luaL_newstate");void(*ol)(L*)=dlsym(h,"luaL_openlibs");int(*lf)(L*,const char*)=dlsym(h,"luaL_loadfile");
 int(*ls)(L*,const char*)=dlsym(h,"luaL_loadstring");int(*pc)(L*,int,int,int)=dlsym(h,"lua_pcall");const char*(*ts)(L*,int,size_t*)=dlsym(h,"lua_tolstring");
 L*s=ns();ol(s);char b[4096];snprintf(b,4096,"%s",v[1]);
 FILE*f=fopen(b,"rb");static char src[1<<20];size_t n=fread(src,1,sizeof src-1,f);src[n]=0;
 if(ls(s,src)||pc(s,0,0,0)){fprintf(stderr,"ERRO %s\n",ts(s,-1,0));return 1;}return 0;}
