unit uLiturgiaLlja;

//Liturgia de UM dia em arquivo: o .llja.
//
//E um zip com o JSON de troca de uma liturgia (liturgia.json, o MESMO formato
//do arquivo interno -- ver uLiturgia) mais a subpasta arquivos\ com o que os
//itens de tipo arquivo apontam. Serve para montar a liturgia em casa e levar
//para a igreja, onde esses arquivos nao existem.
//
//Dentro do pacote o dir dos itens de arquivo e relativo a pasta do pacote e
//dir_info vale 'L'. O 'L' NAO sai daqui: na leitura ele e resolvido para
//caminho absoluto e o item volta a ser um arquivo comum, com dir_info 'E'.
//Por isso nem a reproducao nem a edicao da liturgia sabem que o .llja existe.
//
//Zip de terceiro e entrada nao confiavel, e a validacao e dupla, como pediu o
//desenho: nomeSeguroNoPacote recusa entrada que tente escapar da pasta (..\,
//caminho absoluto, unidade) na extracao, e resolveDirDoPacote confere outra
//vez o caminho JA resolvido na leitura do manifesto.
//
//PORTE (secao 5b do CLAUDE.md): a unica dependencia fora da RTL comum e
//System.Zip, usada em gravaLlja e abreLlja. No Lazarus/FPC muda para a unit
//zipper, e e o unico lugar a trocar -- aqui nao ha VCL, nem Windows, nem
//referencia a form nenhum.

interface

uses
  System.Classes, System.SysUtils;

const
  //Manifesto dentro do pacote: JSON no formato de troca, com UMA liturgia.
  //O nome do desenho original (liturgia.lja) e aceito na leitura.
  MANIFESTO_LLJA = 'liturgia.json';
  MANIFESTO_LLJA_ALT = 'liturgia.lja';

  //Subpasta do pacote onde os arquivos dos itens viajam.
  PASTA_ARQUIVOS_LLJA = 'arquivos';

  //Valor de dir_info que diz "relativo a pasta da liturgia". So existe dentro
  //do pacote, nunca no liturgia.json nem no liturgia.ja.
  DIR_INFO_LOCAL = 'L';

type
  //Aviso de andamento das operacoes que mexem em muitos bytes. feito e total
  //contam BYTES; nome e o arquivo da vez, para a tela ter o que mostrar.
  //
  //E retorno de chamada, e nao uma tela aqui dentro, porque esta unit nao tem
  //VCL (secao 5b). Quem passa decide se mostra algo e a partir de que tamanho.
  //
  //CUIDADO AO LER total: o TZipFile.Add da RTL le o arquivo de origem DUAS
  //vezes -- uma para copiar e outra para calcular o CRC32 (conferido no fonte,
  //System.Zip.pas). Por isso a gravacao conta PASSADAS_GRAVACAO passadas por
  //arquivo: sem isso a barra chegaria ao fim na metade do tempo e ficaria
  //parada la. Na extracao e uma passada so.
  TProgressoLlja = procedure(const feito, total: Int64; const nome: string) of object;

const
  //Quantas vezes a gravacao le cada arquivo de origem. Ver o comentario acima.
  //No porte para o FPC, se a zipper ler uma vez so, isto vira 1 -- e enquanto
  //nao virar, a barra apenas anda em dobro, que e inofensivo.
  PASSADAS_GRAVACAO = 2;

//Nome livre dentro de arquivos\. Na colisao entra um numero sequencial antes
//da extensao: "video.mp4", "video (2).mp4". O nome escolhido e ACRESCENTADO a
//usados, para a chamada seguinte ja considerar ele.
function nomeLivreNoPacote(usados: TStrings; const nomeArquivo: string): string;

//Grava o pacote. nomes e origens sao listas PARALELAS: nomes[i] e o nome
//dentro de arquivos\ e origens[i] o caminho absoluto de onde copiar.
procedure gravaLlja(const destino, jsonDoDia: string; nomes, origens: TStrings;
  progresso: TProgressoLlja = nil);

//Atualiza SO o manifesto do pacote, ACRESCENTANDO ao fim em vez de regravar
//tudo. nomes e origens sao as mesmas listas do gravaLlja, e servem aqui para
//conferir que o conjunto de arquivos do pacote nao mudou.
//
//POR QUE EXISTE: quase toda mexida na guia Avulsa muda so o manifesto --
//reordenar, renomear, trocar de cor, anotar. Regravar o pacote inteiro para
//isso custa caro: medido em 136,2 MB/s, um pacote de 734 MB leva ~5,4 s e
//1,5 GB de entrada e saida para atualizar algumas centenas de bytes.
//
//Devolve False quando nao da -- arquivo entrou ou saiu do pacote, lixo de
//trocas anteriores acumulado, teto do formato. Ai quem chama usa o gravaLlja,
//que reescreve tudo e de quebra compacta. Ver o uZipNoLugar para o porque de
//escrever no fim ser seguro, inclusive contra queda de energia.
function atualizaManifestoLlja(const destino, jsonDoDia: string;
  nomes, origens: TStrings): Boolean;

//Abre o pacote: extrai o conteudo para pastaDestino (criada se preciso) e
//devolve o texto do manifesto, que NAO vai para o disco. Levanta excecao com
//mensagem pronta quando o pacote deve ser recusado.
function abreLlja(const origem, pastaDestino: string;
  progresso: TProgressoLlja = nil): string;

//Repoe na pasta de extracao os arquivos que o pacote tem e a pasta nao.
//Devolve quantos repos.
//
//EXISTE POR CAUSA DE UMA PERDA REAL, medida no pacote do usuario em
//2026-12-05: a remontagem do .llja monta a lista de arquivos a partir da
//PASTA DE EXTRACAO, entao pasta sem o arquivo produzia pacote sem o arquivo
//-- e os 8,5 MB que estavam guardados foram embora. Repor antes de remontar
//fecha isso.
//
//Repoe SO os nomes pedidos, nunca o pacote todo: quem chama passa os nomes
//que os itens ainda citam. Repor tudo desfaria a faxina do carregamento, que
//e o jeito sancionado de um arquivo sair do pacote.
//
//Nunca passa por cima do que ja esta na pasta: o que esta la e o que o
//usuario tem agora, e pode ser mais novo que o do pacote. Nome que o pacote
//tambem nao tem e ignorado -- ai o arquivo nao existe em lugar nenhum.
function repoeDoPacote(const origem, pastaDestino: string;
  nomes: TStrings; progresso: TProgressoLlja = nil): Integer;

//Algum arquivo da pasta de extracao difere do que esta no pacote?
//
//Serve para o caso do arquivo EDITADO: quem abre o .pptx da Avulsa,
//edita e salva nao mexe na liturgia, entao nada pedia a regravacao do
//pacote -- e o dir_temp e apagado ao fechar o programa, levando a edicao.
//
//Compara TAMANHO, e so. Data nao serve: a extracao grava o arquivo agora,
//nao com a data que o zip guardou, entao a data sempre diferiria. Edicao
//que deixe o arquivo do mesmo tamanho exato passa batido, e e o preco de
//uma pergunta que roda ao fechar e tem de ser barata.
function pastaDifereDoPacote(const origem, pastaDestino: string): Boolean;

//Resolve o dir de um item do pacote para caminho absoluto dentro de
//pastaLiturgia. Devolve vazio quando o caminho escapa dela.
function resolveDirDoPacote(const pastaLiturgia, dir: string): string;

//True quando a entrada do zip pode ser extraida com seguranca.
function nomeSeguroNoPacote(const nome: string): Boolean;

//Entrada que representa diretorio, nao arquivo: e pulada, nao recusada.
function ehPastaNoPacote(const nome: string): Boolean;

//Nome do arquivo quando ele esta DIRETAMENTE dentro de pasta; vazio quando
//esta em outro lugar. Serve para a sincronizacao saber o que ja faz parte
//do pacote e o que veio de fora e precisa ser copiado para dentro.
function nomeDentroDaPasta(const caminho, pasta: string): string;

implementation

uses
  System.Zip, uZipNoLugar;

//Separador do zip e a barra normal, mas pacote feito no Windows pode trazer a
//invertida. Tudo e comparado na forma normalizada.
function comBarraNormal(const nome: string): string;
begin
  Result := StringReplace(Trim(nome), '\', '/', [rfReplaceAll]);
end;

function caminhoLocal(const nome: string): string;
begin
  Result := StringReplace(comBarraNormal(nome), '/', PathDelim, [rfReplaceAll]);
end;

function ehPastaNoPacote(const nome: string): Boolean;
var
  s: string;
begin
  s := comBarraNormal(nome);
  Result := (s = '') or (Copy(s, Length(s), 1) = '/');
end;

function nomeSeguroNoPacote(const nome: string): Boolean;
var
  s: string;
begin
  Result := False;
  s := comBarraNormal(nome);

  if (s = '') then
    Exit;

  //Unidade (c:\...) ou caminho de rede.
  if (Pos(':', s) > 0) then
    Exit;

  //Raiz.
  if (Copy(s, 1, 1) = '/') then
    Exit;

  //Sobe de pasta, em qualquer posicao.
  if (s = '..') or (Copy(s, 1, 3) = '../') or (Pos('/../', s) > 0) or
     (Copy(s, Length(s) - 2, 3) = '/..') then
    Exit;

  Result := True;
end;

function nomeLivreNoPacote(usados: TStrings; const nomeArquivo: string): string;
var
  base, ext, tentativa: string;
  n: Integer;
begin
  base := ExtractFileName(Trim(nomeArquivo));

  if (base = '') then
    base := 'arquivo';

  ext := ExtractFileExt(base);
  base := Copy(base, 1, Length(base) - Length(ext));

  tentativa := base + ext;
  n := 1;

  while (usados <> nil) and (usados.IndexOf(tentativa) >= 0) do
  begin
    Inc(n);
    tentativa := base + ' (' + IntToStr(n) + ')' + ext;
  end;

  if (usados <> nil) then
    usados.Add(tentativa);

  Result := tentativa;
end;

function nomeDentroDaPasta(const caminho, pasta: string): string;
var
  base: string;
begin
  Result := '';

  if (Trim(caminho) = '') or (Trim(pasta) = '') then
    Exit;

  base := IncludeTrailingPathDelimiter(ExpandFileName(pasta));

  if not SameText(ExtractFilePath(ExpandFileName(caminho)), base) then
    Exit;

  Result := ExtractFileName(caminho);
end;

type
  //Fluxo que avisa quanto ja passou por ele, embrulhando outro fluxo.
  //
  //POR QUE EMBRULHAR O FLUXO, e nao avisar por arquivo: o TZipFile dispara o
  //OnProgress dele uma vez por entrada, e com zcStored nem passa pelo caminho
  //que avisa durante a compressao. Num pacote com um video de 300 MB e mais
  //nada, isso e uma barra parada em zero que salta para 100 no fim. Embrulhado,
  //o aviso sai a cada bloco do buffer de copia (60 KB).
  //
  //feito e PONTEIRO para o acumulado de quem chama: a mesma barra atravessa
  //varios arquivos, entao o total e a soma de todos e cada fluxo apenas
  //continua de onde o anterior parou.
  TFluxoProgresso = class(TStream)
  private
    FInterno: TStream;
    FProgresso: TProgressoLlja;
    FFeito: PInt64;
    FTotal: Int64;
    FNome: string;
    procedure avisa(lidos: Longint);
  public
    constructor Create(interno: TStream; progresso: TProgressoLlja;
      feito: PInt64; const total: Int64; const nome: string);
    function Read(var Buffer; Count: Longint): Longint; override;
    function Write(const Buffer; Count: Longint): Longint; override;
    function Seek(const Offset: Int64; Origin: TSeekOrigin): Int64; override;
  end;

constructor TFluxoProgresso.Create(interno: TStream;
  progresso: TProgressoLlja; feito: PInt64; const total: Int64;
  const nome: string);
begin
  inherited Create;
  FInterno := interno;
  FProgresso := progresso;
  FFeito := feito;
  FTotal := total;
  FNome := nome;
end;

procedure TFluxoProgresso.avisa(lidos: Longint);
begin
  if (lidos <= 0) then
    Exit;

  if (FFeito <> nil) then
    FFeito^ := FFeito^ + lidos;

  if Assigned(FProgresso) and (FFeito <> nil) then
    FProgresso(FFeito^, FTotal, FNome);
end;

function TFluxoProgresso.Read(var Buffer; Count: Longint): Longint;
begin
  Result := FInterno.Read(Buffer, Count);
  avisa(Result);
end;

function TFluxoProgresso.Write(const Buffer; Count: Longint): Longint;
begin
  Result := FInterno.Write(Buffer, Count);
  avisa(Result);
end;

function TFluxoProgresso.Seek(const Offset: Int64; Origin: TSeekOrigin): Int64;
begin
  //Tem de delegar: o TZipFile le Size e volta a Position inicial para a
  //passada do CRC, e Size do TStream sai justamente de um Seek para o fim.
  Result := FInterno.Seek(Offset, Origin);
end;

//Grava uma entrada do pacote EM FLUXO, sem carregar ela inteira na memoria.
//
//O caminho obvio seria zip.Read(nome, dados: TBytes) seguido de gravar os
//bytes, e era o que estava aqui. Mas o LouvorJA e Win32, e uma alocacao unica
//desse tamanho tem teto: medido num console VAZIO (melhor caso possivel, sem
//VCL, sem BASS, sem banco), 288 MB aloca e 320 MB levanta EOutOfMemory. Ou
//seja: video de culto um pouco grande NAO PODIA SER EXTRAIDO -- e a falha
//deixava a extracao pela metade, que e justamente o estado de onde o programa
//remonta o pacote, perdendo o arquivo de verdade.
//
//O tamanho vem do DIRETORIO CENTRAL (zip.FileInfo), nunca do cabecalho local
//devolvido aqui: entrada gravada com descritor de dados traz zeros no local, e
//e por isso que o proprio TZipFile.Extract da RTL le o tamanho da outra ponta.
//
//PORTE: TZipFile e da RTL do Delphi; no FPC o equivalente da unit zipper tem o
//mesmo par (stream de descompressao mais tamanho pelo diretorio central).
procedure gravaDoStream(zip: TZipFile; indice: Integer; const caminho: string;
  progresso: TProgressoLlja = nil; feito: PInt64 = nil; const total: Int64 = 0);
var
  entrada: TStream;
  cabecalho: TZipHeader;
  fonte: TStream;
  destino: TFileStream;
  tamanho: Int64;
begin
  tamanho := zip.FileInfo[indice].UncompressedSize;

  zip.Read(indice, entrada, cabecalho);
  try
    fonte := entrada;

    if Assigned(progresso) and (feito <> nil) then
      fonte := TFluxoProgresso.Create(entrada, progresso, feito, total,
                                      ExtractFileName(caminho));
    try
      destino := TFileStream.Create(caminho, fmCreate);
      try
        //CopyFrom COM contagem usa buffer proprio de 60 KB, entao a memoria nao
        //depende do tamanho do arquivo. Com contagem ZERO ele copiaria o stream
        //inteiro, o que aqui estaria errado -- dai a guarda do tamanho.
        if (tamanho > 0) then
          destino.CopyFrom(fonte, tamanho);
      finally
        destino.Free;
      end;
    finally
      if (fonte <> entrada) then
        fonte.Free;
    end;
  finally
    //Quem pede o stream e quem libera: e o que o Extract da RTL faz.
    entrada.Free;
  end;
end;

//Texto UTF-8, pulando o BOM se o manifesto vier com um.
function textoUtf8(const dados: TBytes): string;
begin
  if (Length(dados) >= 3) and (dados[0] = $EF) and (dados[1] = $BB) and
     (dados[2] = $BF) then
    Result := TEncoding.UTF8.GetString(dados, 3, Length(dados) - 3)
  else
    Result := TEncoding.UTF8.GetString(dados);
end;

function tamanhoDoArquivo(const caminho: string): Int64;
var
  f: TSearchRec;
begin
  Result := 0;

  if (FindFirst(caminho, faAnyFile, f) = 0) then
  try
    Result := f.Size;
  finally
    FindClose(f);
  end;
end;

procedure gravaLlja(const destino, jsonDoDia: string; nomes, origens: TStrings;
  progresso: TProgressoLlja);
var
  zip: TZipFile;
  i: Integer;
  nome, origem: string;
  total, feito: Int64;
  fonte: TFileStream;
  fluxo: TFluxoProgresso;
begin
  if (nomes = nil) <> (origens = nil) then
    raise Exception.Create('Liturgia: listas de arquivos do pacote inconsistentes.');

  if (nomes <> nil) and (nomes.Count <> origens.Count) then
    raise Exception.Create('Liturgia: listas de arquivos do pacote com tamanhos diferentes.');

  //O total e medido ANTES de abrir o zip: a tela precisa saber desde o
  //primeiro aviso se vale aparecer, e so o total diz isso.
  total := 0;
  feito := 0;

  if Assigned(progresso) and (origens <> nil) then
    for i := 0 to origens.Count - 1 do
      total := total + tamanhoDoArquivo(Trim(origens[i])) * PASSADAS_GRAVACAO;

  zip := TZipFile.Create;
  try
    zip.Open(destino, zmWrite);
    try
      zip.Add(TEncoding.UTF8.GetBytes(jsonDoDia), MANIFESTO_LLJA);

      if (nomes <> nil) then
        for i := 0 to nomes.Count - 1 do
        begin
          nome := Trim(nomes[i]);
          origem := Trim(origens[i]);

          if (nome = '') or (origem = '') or not FileExists(origem) then
            Continue;

          //zcStored: mp3, opus e jpg ja sao comprimidos, e o pacote e
          //regravado a cada mexida na guia Avulsa. Recomprimir custaria
          //tempo sem tirar um byte.
          if not Assigned(progresso) then
            zip.Add(origem, PASTA_ARQUIVOS_LLJA + '/' + nome, zcStored)
          else
          begin
            //Com progresso a origem vai por fluxo, para o aviso sair durante
            //a copia. A diferenca em relacao ao Add(nomeDoArquivo) e que a
            //entrada fica com a data de AGORA em vez da data do arquivo --
            //inofensivo aqui, porque a extracao nao repoe data e o
            //pastaDifereDoPacote compara tamanho, nunca data.
            fonte := TFileStream.Create(origem, fmOpenRead or fmShareDenyWrite);
            try
              fluxo := TFluxoProgresso.Create(fonte, progresso, @feito, total,
                                              nome);
              try
                zip.Add(fluxo, PASTA_ARQUIVOS_LLJA + '/' + nome, zcStored);
              finally
                fluxo.Free;
              end;
            finally
              fonte.Free;
            end;
          end;
        end;
    finally
      zip.Close;
    end;
  finally
    zip.Free;
  end;
end;

function atualizaManifestoLlja(const destino, jsonDoDia: string;
  nomes, origens: TStrings): Boolean;
var
  esperadas: TStringList;
  i, cresceu: Integer;
  nome, origem: string;
begin
  Result := False;

  if (nomes = nil) <> (origens = nil) then
    Exit;

  if (nomes <> nil) and (nomes.Count <> origens.Count) then
    Exit;

  esperadas := TStringList.Create;
  try
    esperadas.Add(MANIFESTO_LLJA);

    //O MESMO filtro do gravaLlja, e isto e o que faz a conferencia valer: o
    //conjunto esperado tem de ser exatamente o que uma regravacao produziria.
    //Origem que sumiu do disco nao entra la, entao nao pode entrar aqui.
    if (nomes <> nil) then
      for i := 0 to nomes.Count - 1 do
      begin
        nome := Trim(nomes[i]);
        origem := Trim(origens[i]);

        if (nome = '') or (origem = '') or not FileExists(origem) then
          Continue;

        esperadas.Add(PASTA_ARQUIVOS_LLJA + '/' + nome);
      end;

    Result := trocaEntradaAcrescentando(destino, MANIFESTO_LLJA,
                TEncoding.UTF8.GetBytes(jsonDoDia), esperadas, cresceu);
  finally
    esperadas.Free;
  end;
end;

function abreLlja(const origem, pastaDestino: string;
  progresso: TProgressoLlja): string;
var
  zip: TZipFile;
  entradas: TArray<string>;
  i: Integer;
  nome, alvo, base, manifesto: string;
  dados: TBytes;
  total, feito: Int64;
begin
  manifesto := '';
  base := IncludeTrailingPathDelimiter(pastaDestino);
  total := 0;
  feito := 0;

  zip := TZipFile.Create;
  try
    zip.Open(origem, zmRead);
    try
      entradas := zip.FileNames;

      //Uma passada so na extracao, e o tamanho sai do diretorio central.
      //
      //O MANIFESTO FICA FORA DA CONTA, e isto nao e detalhe: ele e lido de uma
      //vez com zip.Read, sem passar pelo fluxo que avisa, entao soma-lo faria
      //a barra parar antes do fim para sempre. O teste tprog.dpr mediu isso.
      if Assigned(progresso) then
        for i := 0 to High(entradas) do
          if not ehPastaNoPacote(entradas[i]) and
             not SameText(comBarraNormal(entradas[i]), MANIFESTO_LLJA) and
             not SameText(comBarraNormal(entradas[i]), MANIFESTO_LLJA_ALT) then
            total := total + zip.FileInfo[i].UncompressedSize;

      if not ForceDirectories(base) then
        raise Exception.Create('Liturgia: não foi possível criar a pasta ' + base);

      for i := 0 to High(entradas) do
      begin
        nome := entradas[i];

        if ehPastaNoPacote(nome) then
          Continue;

        if not nomeSeguroNoPacote(nome) then
          raise Exception.Create(
            'Este arquivo de liturgia tem uma entrada com caminho inválido (' +
            nome + ') e não pode ser aberto.');

        //O manifesto fica so em memoria: no disco ele nao serve para nada e
        //poderia ser confundido com o liturgia.json do programa. Ele e o unico
        //que ainda e lido de uma vez, porque e pequeno por construcao.
        if SameText(comBarraNormal(nome), MANIFESTO_LLJA) or
           SameText(comBarraNormal(nome), MANIFESTO_LLJA_ALT) then
        begin
          zip.Read(i, dados);
          manifesto := textoUtf8(dados);
          Continue;
        end;

        //Arquivo vai EM FLUXO: ver o porque no cabecalho do gravaDoStream.
        alvo := base + caminhoLocal(nome);
        ForceDirectories(ExtractFilePath(alvo));
        gravaDoStream(zip, i, alvo, progresso, @feito, total);
      end;
    finally
      zip.Close;
    end;
  finally
    zip.Free;
  end;

  if (Trim(manifesto) = '') then
    raise Exception.Create(
      'Este arquivo não parece ser uma liturgia: falta o ' + MANIFESTO_LLJA +
      ' dentro dele.');

  Result := manifesto;
end;

function repoeDoPacote(const origem, pastaDestino: string;
  nomes: TStrings; progresso: TProgressoLlja): Integer;
var
  zip: TZipFile;
  entradas: TArray<string>;
  repor: TArray<Integer>;
  i, j, n: Integer;
  nome, curto, alvo, base: string;
  pedido: Boolean;
  total, feito: Int64;
begin
  Result := 0;
  total := 0;
  feito := 0;

  if (nomes = nil) or (nomes.Count = 0) or not FileExists(origem) then
    Exit;

  base := IncludeTrailingPathDelimiter(pastaDestino);

  zip := TZipFile.Create;
  try
    zip.Open(origem, zmRead);
    try
      entradas := zip.FileNames;

      //DUAS passadas, e a primeira so le o diretorio central: e ela que da o
      //total em bytes antes de o primeiro byte ser copiado, sem o que a tela
      //de progresso nao teria como decidir se vale aparecer.
      n := 0;
      SetLength(repor, Length(entradas));

      for i := 0 to High(entradas) do
      begin
        nome := entradas[i];

        if ehPastaNoPacote(nome) or not nomeSeguroNoPacote(nome) then
          Continue;

        //O manifesto nunca vai para o disco -- ver abreLlja.
        if SameText(comBarraNormal(nome), MANIFESTO_LLJA) or
           SameText(comBarraNormal(nome), MANIFESTO_LLJA_ALT) then
          Continue;

        curto := ExtractFileName(caminhoLocal(nome));

        //Comparacao sem caixa feita AQUI, e nao por nomes.IndexOf: assim a
        //funcao nao depende de quem chama ter posto CaseSensitive em False.
        pedido := False;
        for j := 0 to nomes.Count - 1 do
          if SameText(Trim(nomes[j]), curto) then
          begin
            pedido := True;
            Break;
          end;

        if not pedido then
          Continue;

        if FileExists(base + caminhoLocal(nome)) then
          Continue;

        repor[n] := i;
        Inc(n);
        total := total + zip.FileInfo[i].UncompressedSize;
      end;

      for j := 0 to n - 1 do
      begin
        i := repor[j];
        alvo := base + caminhoLocal(entradas[i]);
        ForceDirectories(ExtractFilePath(alvo));
        gravaDoStream(zip, i, alvo, progresso, @feito, total);
        Inc(Result);
      end;
    finally
      zip.Close;
    end;
  finally
    zip.Free;
  end;
end;

function pastaDifereDoPacote(const origem, pastaDestino: string): Boolean;
var
  zip: TZipFile;
  j: Integer;
  pasta: string;
  achou: Boolean;
  f: TSearchRec;
begin
  Result := False;

  pasta := IncludeTrailingPathDelimiter(
             IncludeTrailingPathDelimiter(pastaDestino) +
             PASTA_ARQUIVOS_LLJA);

  if not DirectoryExists(pasta) or not FileExists(origem) then
    Exit;

  zip := TZipFile.Create;
  try
    zip.Open(origem, zmRead);
    try
      if FindFirst(pasta + '*', faAnyFile, f) = 0 then
      try
        repeat
          if (f.Attr and faDirectory) <> 0 then
            Continue;

          achou := False;

          for j := 0 to zip.FileCount - 1 do
            if SameText(ExtractFileName(caminhoLocal(zip.FileName[j])),
                        f.Name) then
            begin
              achou := True;

              if (zip.FileInfo[j].UncompressedSize <> f.Size) then
                Exit(True);

              Break;
            end;

          //Arquivo na pasta que o pacote nao tem: ou e novidade que
          //ainda nao foi guardada, ou sobra que a faxina vai tirar. Nos
          //dois casos regravar e o certo.
          if not achou then
            Exit(True);
        until FindNext(f) <> 0;
      finally
        FindClose(f);
      end;
    finally
      zip.Close;
    end;
  finally
    zip.Free;
  end;
end;

function resolveDirDoPacote(const pastaLiturgia, dir: string): string;
var
  base, alvo: string;
begin
  Result := '';

  if (Trim(dir) = '') or (Trim(pastaLiturgia) = '') then
    Exit;

  //Primeira trava: o nome em si.
  if not nomeSeguroNoPacote(dir) then
    Exit;

  base := IncludeTrailingPathDelimiter(ExpandFileName(pastaLiturgia));
  alvo := ExpandFileName(base + caminhoLocal(dir));

  //Segunda trava: o caminho JA resolvido tem de continuar dentro da pasta.
  //ExpandFileName desfaz o que sobrou de .. e de separador repetido.
  if (Length(alvo) <= Length(base)) or
     not SameText(Copy(alvo, 1, Length(base)), base) then
    Exit;

  Result := alvo;
end;

end.
