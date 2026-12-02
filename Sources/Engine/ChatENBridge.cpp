#include "ChatENBridge.h"
#if __has_include(<llama/llama.h>)
#include <llama/llama.h>
#else
#include <llama.h>
#endif
#include <atomic>
#include <algorithm>
#include <climits>
#include <cstring>
#include <memory>
#include <mutex>
#include <string>
#include <vector>
#include <exception>
#include <os/proc.h>
#include <sys/stat.h>
struct CEControl { std::atomic<bool> stop{false}; };
CEControl *ce_control_create(){ return new CEControl; }
void ce_control_stop(CEControl *c){ if(c) c->stop=true; }
void ce_control_destroy(CEControl *c){ delete c; }
static std::once_flag backend;
void ce_generate(CEControl *c, const char *path, const char *const *roles,
 const char *const *texts, int32_t count, const char *raw, const char *custom_template,
 uint32_t context, int32_t gpu_layers, int32_t threads, float temperature,
 int32_t top_k, float top_p, float repeat, uint32_t seed, CEEvent event, void *user) {
 auto emit=[&](int kind,const std::string &s,int64_t n=0){event(user,kind,s.data(),(int32_t)s.size(),n);};
 auto fail=[&](const std::string &s){emit(5,s);emit(4,"error");};
 try {
  std::call_once(backend,[]{llama_backend_init();});
  struct stat st{}; if(stat(path,&st)!=0){fail("GGUF-bestand niet beschikbaar");return;}
  // Conservative preflight: model weights must fit the current process budget.
  const uint64_t before=os_proc_available_memory();
  emit(3,"Available memory before load: "+std::to_string(before));
  if(before && (uint64_t)st.st_size>=before){fail("Modelbestand groter dan beschikbaar procesgeheugen");return;}
  auto mp=llama_model_default_params();mp.n_gpu_layers=gpu_layers;
  mp.progress_callback=[](float,void *p){return !static_cast<CEControl*>(p)->stop.load();};mp.progress_callback_user_data=c;
  emit(0,"GGUF laden");
  std::unique_ptr<llama_model,decltype(&llama_model_free)> model(llama_model_load_from_file(path,mp),llama_model_free);
  if(c->stop){emit(4,"cancelled");return;}
  if(!model){fail("llama.cpp kon dit GGUF-model niet laden");return;}
  if(llama_model_has_encoder(model.get()) || !llama_model_has_decoder(model.get())){fail("Deze engine-route ondersteunt alleen decoder-modellen");return;}
  auto vocab=llama_model_get_vocab(model.get());
  char desc[512]{};llama_model_desc(model.get(),desc,sizeof(desc));
  emit(3,std::string("Model: ")+desc);emit(3,"Parameters: "+std::to_string(llama_model_n_params(model.get())));
  for(int i=0;i<llama_model_meta_count(model.get());i++){
   char key[512]{};if(llama_model_meta_key_by_index(model.get(),i,key,sizeof(key))<0)continue;
   int len=llama_model_meta_val_str_by_index(model.get(),i,nullptr,0);if(len<0)continue;
   std::vector<char> val((size_t)len+1);if(llama_model_meta_val_str_by_index(model.get(),i,val.data(),val.size())>=0)emit(3,std::string(key)+": "+val.data());
  }
  emit(3,"Requested GPU layers: "+std::to_string(gpu_layers)+"; backend GPU support: "+(llama_supports_gpu_offload()?"yes":"no"));
  std::string prompt;
  if(raw){prompt=raw;emit(6,"Raw prompt (no template)");}
  else {
   const char *tmpl=custom_template&&*custom_template?custom_template:llama_model_chat_template(model.get(),nullptr);
   if(!tmpl){fail("Geen chattemplate in GGUF; kies ruwe modus of voer een template in");return;}
   emit(6,tmpl);std::vector<llama_chat_message> messages;
   for(int i=0;i<count;i++)messages.push_back({roles[i],texts[i]});
   int len=llama_chat_apply_template(tmpl,messages.data(),messages.size(),true,nullptr,0);
   if(len<0){fail("Chattemplate niet ondersteund door deze llama.cpp-versie; geen stille fallback");return;}
   std::vector<char> buf((size_t)len+1);
   int written=llama_chat_apply_template(tmpl,messages.data(),messages.size(),true,buf.data(),buf.size());
   if(written<0||written>(int)buf.size()){fail("Chattemplate rendering failed");return;}
   prompt.assign(buf.data(),written);
  }
  emit(1,prompt);emit(3,"Tokenizer: add model special tokens = true; parse special tokens = true");
  if(prompt.size()>INT_MAX){fail("Prompt groter dan tokenizer-interface");return;}
  int n=llama_tokenize(vocab,prompt.data(),(int)prompt.size(),nullptr,0,true,true);
  if(n>=0){fail("Geen invoertokens");return;}
  std::vector<llama_token> tokens((size_t)-n);
  n=llama_tokenize(vocab,prompt.data(),(int)prompt.size(),tokens.data(),(int)tokens.size(),true,true);
  if(n<=0){fail("Tokenisatie mislukt");return;} tokens.resize(n);emit(8,"",n);
  uint32_t trained=std::max(1,llama_model_n_ctx_train(model.get()));
  uint64_t avail=os_proc_available_memory();
  // F16 K+V estimate using grouped-query dimensions. Recurrent/hybrid models may differ.
  uint64_t layers=std::max(1,llama_model_n_layer(model.get()));
  uint64_t heads=std::max(1,llama_model_n_head(model.get()));
  uint64_t kvheads=std::max(1,llama_model_n_head_kv(model.get()));
  uint64_t width=std::max(1,llama_model_n_embd(model.get()));
  uint64_t per=std::max<uint64_t>(1,4*layers*width*kvheads/heads);
  uint64_t budget=avail?avail/2:0;
  uint32_t chosen=context?context:(uint32_t)std::min<uint64_t>(trained,budget/per);
  emit(3,"Trained context: "+std::to_string(trained)+"; available after model load: "+std::to_string(avail)+"; estimated KV bytes/token: "+std::to_string(per)+"; automatic KV budget: "+std::to_string(budget));
  if(!chosen||chosen<=(uint32_t)n){fail("Prompt past niet in de gekozen/beschikbare context; niets afgekapt");return;}
  if(avail && (uint64_t)chosen>(context?avail:budget)/per){fail("Gevraagde context overschrijdt de conservatieve geheugenraming");return;}
  auto cp=llama_context_default_params();cp.n_ctx=chosen;cp.n_threads=threads;cp.n_threads_batch=threads;
  cp.n_batch=std::min(cp.n_batch,chosen);cp.n_ubatch=std::min(cp.n_ubatch,cp.n_batch);
  cp.abort_callback=[](void *p){return static_cast<CEControl*>(p)->stop.load();};cp.abort_callback_data=c;
  std::unique_ptr<llama_context,decltype(&llama_free)> ctx(llama_init_from_model(model.get(),cp),llama_free);
  if(!ctx){fail("Contextallocatie mislukt");return;}
  emit(7,"",llama_n_ctx(ctx.get()));emit(3,"Actual batch: "+std::to_string(llama_n_batch(ctx.get()))+"; threads: "+std::to_string(threads));
  if((uint32_t)n>=llama_n_ctx(ctx.get())){fail("Prompt past niet in werkelijke context");return;}
  auto *chain=llama_sampler_chain_init(llama_sampler_chain_default_params());
  if(!chain){fail("Sampler init failed");return;}
  std::unique_ptr<llama_sampler,decltype(&llama_sampler_free)> sampler(chain,llama_sampler_free);
  llama_sampler_chain_add(chain,llama_sampler_init_penalties((int)std::min<uint32_t>(llama_n_ctx(ctx.get()),INT_MAX),repeat,0,0));
  if(temperature<=0)llama_sampler_chain_add(chain,llama_sampler_init_greedy());
  else{llama_sampler_chain_add(chain,llama_sampler_init_top_k(top_k));llama_sampler_chain_add(chain,llama_sampler_init_top_p(top_p,1));llama_sampler_chain_add(chain,llama_sampler_init_temp(temperature));llama_sampler_chain_add(chain,llama_sampler_init_dist(seed));}
  emit(0,"Prompt verwerken");
  int offset=0;while(offset<n){if(c->stop){emit(4,"cancelled");return;}int chunk=std::min<int>(n-offset,llama_n_batch(ctx.get()));if(llama_decode(ctx.get(),llama_batch_get_one(tokens.data()+offset,chunk))!=0){if(c->stop)emit(4,"cancelled");else fail("Prompt decode failed");return;}offset+=chunk;}
  for(auto t:tokens)llama_sampler_accept(chain,t);
  emit(0,"Genereren");
  uint32_t pos=(uint32_t)n;while(pos<llama_n_ctx(ctx.get())){
   if(c->stop){emit(4,"cancelled");return;}
   auto token=llama_sampler_sample(chain,ctx.get(),-1);
   if(llama_vocab_is_eog(vocab,token)){emit(3,"EOG token: "+std::to_string(token));emit(4,"model_eog",token);return;}
   std::vector<char> piece(128);int size=llama_token_to_piece(vocab,token,piece.data(),(int)piece.size(),0,true);
   if(size<0){piece.resize((size_t)-size);size=llama_token_to_piece(vocab,token,piece.data(),(int)piece.size(),0,true);}
   if(size<0){fail("Token decoding failed");return;}
   event(user,2,piece.data(),size,token);++pos;
   if(pos==llama_n_ctx(ctx.get()))break;
   if(llama_decode(ctx.get(),llama_batch_get_one(&token,1))!=0){if(c->stop)emit(4,"cancelled");else fail("Generation decode failed");return;}
  }
  emit(4,"context_full");
 } catch(const std::exception &e){fail(e.what());}catch(...){fail("Unknown engine error");}
}
