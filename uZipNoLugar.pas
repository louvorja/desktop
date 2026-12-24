unit uZipNoLugar;

//Troca UMA entrada de um zip ACRESCENTANDO ao fim, sem reescrever o resto.
//
//PARA QUE SERVE: o pacote da liturgia avulsa (.llja) e regravado a cada
//mexida na guia, e a mexida quase sempre muda so o manifesto -- algumas
//centenas de bytes. Regravar o pacote inteiro para isso custa caro: medido
//em 136,2 MB/s, um pacote de 734 MB leva ~5,4 s e 1,5 GB de entrada e saida
//para atualizar 676 bytes. Acrescentando ao fim, custa os 676 bytes.
//
//POR QUE FUNCIONA: o leitor de zip procura o fim do diretorio central (EOCD)
//varrendo o arquivo DE TRAS PARA FRENTE -- conferido no fonte da RTL, em
//TZipFile.LocateEndOfCentralHeader --, entao o ULTIMO EOCD do arquivo e o que
//vale. Escrevendo depois do fim: a entrada nova, um diretorio central novo
//que cita as entradas mantidas nas posicoes ANTIGAS mais a nova, e um EOCD
//novo. Nada do que ja estava la e tocado, e a entrada velha simplesmente
//deixa de ser citada.
//
//E SOBREVIVE A QUEDA DE ENERGIA, que e a outra razao de ser deste caminho:
//morrendo no meio da escrita, o EOCD novo nao existe e a varredura acha o
//ANTIGO, que continua valido e descreve o pacote como ele estava. Isso vale
//enquanto o pedaco acrescentado couber na janela de varredura de 64 KB -- se
//o acrescimo empurrar o EOCD antigo para fora dela, morrer no meio deixaria
//o pacote ilegivel. Por isso o LIMITE_ACRESCIMO: acima dele a funcao RECUSA
//e quem chama regrava o pacote inteiro, que e o caminho seguro de sempre.
//
//O QUE ELA NAO FAZ, de proposito: nao acrescenta arquivo, nao remove arquivo
//e nao recompacta. O conjunto de entradas tem de ser exatamente o esperado,
//senao ela recusa. Fazer mais exigiria decidir se o arquivo em disco mudou,
//e a unica resposta barata (comparar tamanho) erra para edicao do mesmo
//tamanho -- em pacote de centenas de MB, errar significa perder o arquivo.
//Recusar e devolver o trabalho para a regravacao inteira nao erra nunca.
//
//DESPERDICIO: a entrada velha continua ocupando lugar no arquivo, que so
//cresce. Para isso nao virar bola de neve ao longo dos anos, a funcao mede
//quanto do arquivo ja e lixo e RECUSA acima de LIMITE_DESPERDICIO -- a
//regravacao inteira que vem em seguida compacta. Assim o pacote se cura
//sozinho e nao ha estado a guardar entre uma sessao e outra.
//
//PORTE (secao 5b do CLAUDE.md): so System.Classes e System.SysUtils. Nao usa
//System.Zip, nem VCL, nem Windows -- porta para o Lazarus sem alterar nada.

interface

uses
  System.Classes, System.SysUtils;

const
  //Maior acrescimo aceito, em bytes. E o que mantem o EOCD antigo dentro da
  //janela que o leitor varre, e e dai que vem a seguranca contra queda de
  //energia: morrendo no meio, o leitor tem de ENCONTRAR o EOCD antigo.
  //
  //A conta: a varredura cobre os ultimos 65535 bytes ($FFFF, conferido na
  //RTL), e o EOCD antigo fica a acrescimo + 22 bytes do fim. Entao o teto
  //duro e ~65 KB; 48 KB deixa 16 KB de margem.
  //
  //O que o acrescimo tem dentro: o manifesto novo mais um diretorio central
  //de ~46 bytes por entrada. Medido num pacote real de 36 itens, 6,9 KB.
  //Liturgia grande demais para caber aqui nao quebra nada -- a funcao recusa
  //e o pacote e regravado inteiro, como antes.
  LIMITE_ACRESCIMO = 48 * 1024;

  //Teto do formato: os campos de tamanho e deslocamento do zip sao de 32 bits
  //e nao ha zip64 aqui. Com margem, para o acrescimo nunca cruzar a linha.
  LIMITE_ZIP = Int64(4000) * 1024 * 1024;

  //Quanto lixo o arquivo pode carregar antes de valer a pena reescrever. Com
  //o manifesto da liturgia em ~1 KB por troca, 8 MB sao milhares de edicoes
  //-- na pratica o pacote e compactado muito raramente, que e o ponto.
  LIMITE_DESPERDICIO = Int64(8) * 1024 * 1024;

//Troca o conteudo de nomeEntrada por dados, acrescentando ao fim de arquivo.
//
//esperadas e o conjunto EXATO de nomes que o pacote tem de conter, incluindo
//nomeEntrada, escritos como o zip os guarda (com barra normal). Diferindo em
//um nome que seja, a funcao recusa.
//
//Devolve False sem tocar no arquivo sempre que nao for seguro: arquivo
//ausente, formato que ela nao conhece, zip64, conjunto de entradas diferente
//do esperado, acrescimo grande demais ou teto do formato. Quem chama regrava
//o pacote inteiro nesse caso.
//
//cresceu recebe quantos bytes foram acrescentados (0 quando recusa).
function trocaEntradaAcrescentando(const arquivo, nomeEntrada: string;
  const dados: TBytes; esperadas: TStrings; out cresceu: Integer): Boolean;

//CRC32 do padrao do zip. Exposta porque o teste precisa conferir o que foi
//gravado sem depender da implementacao de dentro.
function crc32Zip(const dados: TBytes): Cardinal;

implementation

const
  ASSINATURA_EOCD = $06054B50;
  ASSINATURA_CENTRAL = $02014B50;
  ASSINATURA_LOCAL = $04034B50;

  TAM_EOCD = 22;
  TAM_CENTRAL = 46;
  TAM_LOCAL = 30;

  //Janela que o leitor varre de tras para frente procurando o EOCD.
  JANELA_EOCD = $FFFF;

var
  tabelaCrc: array[0..255] of Cardinal;
  tabelaPronta: Boolean = False;

procedure montaTabelaCrc;
var
  i, j: Integer;
  c: Cardinal;
begin
  for i := 0 to 255 do
  begin
    c := Cardinal(i);

    for j := 0 to 7 do
      if (c and 1) <> 0
        then c := $EDB88320 xor (c shr 1)
        else c := c shr 1;

    tabelaCrc[i] := c;
  end;

  tabelaPronta := True;
end;

function crc32Zip(const dados: TBytes): Cardinal;
var
  i: Integer;
begin
  if not tabelaPronta then
    montaTabelaCrc;

  Result := $FFFFFFFF;

  for i := 0 to High(dados) do
    Result := tabelaCrc[(Result xor dados[i]) and $FF] xor (Result shr 8);

  Result := Result xor $FFFFFFFF;
end;

//Leitura e escrita em little-endian, que e o que o formato manda, e feitas a
//mao para nao depender da ordem de bytes da maquina.
function leU16(const b: TBytes; p: Integer): Word;
begin
  Result := Word(b[p]) or (Word(b[p + 1]) shl 8);
end;

function leU32(const b: TBytes; p: Integer): Cardinal;
begin
  Result := Cardinal(b[p]) or (Cardinal(b[p + 1]) shl 8) or
            (Cardinal(b[p + 2]) shl 16) or (Cardinal(b[p + 3]) shl 24);
end;

procedure poeU16(fluxo: TStream; v: Word);
var
  b: array[0..1] of Byte;
begin
  b[0] := Byte(v);
  b[1] := Byte(v shr 8);
  fluxo.WriteBuffer(b, 2);
end;

procedure poeU32(fluxo: TStream; v: Cardinal);
var
  b: array[0..3] of Byte;
begin
  b[0] := Byte(v);
  b[1] := Byte(v shr 8);
  b[2] := Byte(v shr 16);
  b[3] := Byte(v shr 24);
  fluxo.WriteBuffer(b, 4);
end;

//Data e hora no formato DOS, que e o que o zip guarda. Fora da faixa que o
//formato representa (antes de 1980), usa o comeco dela.
procedure dataDosAgora(out hora, data: Word);
var
  a, m, d, hh, mm, ss, ms: Word;
begin
  DecodeDate(Now, a, m, d);
  DecodeTime(Now, hh, mm, ss, ms);

  if (a < 1980) then
  begin
    a := 1980;
    m := 1;
    d := 1;
  end;

  hora := (hh shl 11) or (mm shl 5) or (ss div 2);
  data := ((a - 1980) shl 9) or (m shl 5) or d;
end;

//Acha o EOCD varrendo de tras para frente, como o leitor faz, e devolve a
//posicao dele. -1 quando nao acha ou quando ele nao termina no fim do
//arquivo -- EOCD seguido de outra coisa e pacote que esta unit nao entende.
function achaEocd(fluxo: TStream): Int64;
var
  janela: TBytes;
  inicio, tam: Int64;
  i: Integer;
begin
  Result := -1;

  if (fluxo.Size < TAM_EOCD) then
    Exit;

  tam := fluxo.Size;

  if (tam > JANELA_EOCD) then
    tam := JANELA_EOCD;

  inicio := fluxo.Size - tam;
  SetLength(janela, tam);
  fluxo.Position := inicio;
  fluxo.ReadBuffer(janela[0], tam);

  for i := Integer(tam) - TAM_EOCD downto 0 do
    if (leU32(janela, i) = ASSINATURA_EOCD) then
    begin
      //So vale o EOCD que termina EXATAMENTE no fim do arquivo: o leitor
      //pega o ultimo, e um comentario de tamanho diferente do que sobra
      //significa que o que achamos nao e o que ele vai achar.
      if (Int64(leU16(janela, i + 20)) <> fluxo.Size - (inicio + i + TAM_EOCD)) then
        Exit;

      Exit(inicio + i);
    end;
end;

function trocaEntradaAcrescentando(const arquivo, nomeEntrada: string;
  const dados: TBytes; esperadas: TStrings; out cresceu: Integer): Boolean;
var
  fluxo: TFileStream;
  bloco: TBytesStream;
  cab, central: TBytes;
  nomes: TStringList;
  posEocd, posCentral, fimOriginal, fimCentral: Int64;
  tamCentral: Cardinal;
  quantas, i, p, nomeLen, extraLen, comentLen, tamReg, quantasNovas: Integer;
  usados: Int64;
  nome, nomeBusca: string;
  bytesNome, bytesBloco: TBytes;
  hora, data: Word;
  crc: Cardinal;
  achouEntrada: Boolean;
begin
  Result := False;
  cresceu := 0;

  if (Trim(arquivo) = '') or (Trim(nomeEntrada) = '') or
     not FileExists(arquivo) or (esperadas = nil) then
    Exit;

  fluxo := TFileStream.Create(arquivo, fmOpenReadWrite or fmShareExclusive);
  try
    if (fluxo.Size >= LIMITE_ZIP) then
      Exit;

    posEocd := achaEocd(fluxo);

    if (posEocd < 0) then
      Exit;

    SetLength(cab, TAM_EOCD);
    fluxo.Position := posEocd;
    fluxo.ReadBuffer(cab[0], TAM_EOCD);

    quantas := leU16(cab, 10);
    tamCentral := leU32(cab, 12);
    posCentral := leU32(cab, 16);

    //Zip64 e pacote de varios volumes nao entram aqui.
    if (leU16(cab, 4) <> 0) or (leU16(cab, 6) <> 0) or
       (leU16(cab, 8) <> quantas) or (quantas = $FFFF) or
       (tamCentral = $FFFFFFFF) or (Cardinal(posCentral) = $FFFFFFFF) then
      Exit;

    if (posCentral < 0) or (posCentral + Int64(tamCentral) > posEocd) then
      Exit;

    SetLength(central, tamCentral);

    if (tamCentral > 0) then
    begin
      fluxo.Position := posCentral;
      fluxo.ReadBuffer(central[0], tamCentral);
    end;

    nomeBusca := StringReplace(nomeEntrada, PathDelim, '/', [rfReplaceAll]);

    bloco := TBytesStream.Create;
    nomes := TStringList.Create;
    try
      nomes.CaseSensitive := True;

      //Primeiro a entrada nova, que vai morar logo depois do fim de hoje.
      fimOriginal := fluxo.Size;
      dataDosAgora(hora, data);
      crc := crc32Zip(dados);
      bytesNome := TEncoding.UTF8.GetBytes(nomeBusca);

      poeU32(bloco, ASSINATURA_LOCAL);
      poeU16(bloco, 20);
      poeU16(bloco, 0);
      poeU16(bloco, 0);
      poeU16(bloco, hora);
      poeU16(bloco, data);
      poeU32(bloco, crc);
      poeU32(bloco, Length(dados));
      poeU32(bloco, Length(dados));
      poeU16(bloco, Length(bytesNome));
      poeU16(bloco, 0);
      bloco.WriteBuffer(bytesNome[0], Length(bytesNome));

      if (Length(dados) > 0) then
        bloco.WriteBuffer(dados[0], Length(dados));

      //Agora o diretorio central novo: os registros antigos sao copiados
      //BYTE A BYTE, inclusive o deslocamento do cabecalho local, que nao
      //mudou -- e o que torna esta escrita barata.
      posCentral := fimOriginal + bloco.Size;
      quantasNovas := 0;
      achouEntrada := False;
      usados := 0;
      p := 0;

      for i := 0 to quantas - 1 do
      begin
        if (p + TAM_CENTRAL > Integer(tamCentral)) or
           (leU32(central, p) <> ASSINATURA_CENTRAL) then
          Exit;

        nomeLen := leU16(central, p + 28);
        extraLen := leU16(central, p + 30);
        comentLen := leU16(central, p + 32);
        tamReg := TAM_CENTRAL + nomeLen + extraLen + comentLen;

        if (p + tamReg > Integer(tamCentral)) then
          Exit;

        //Quanto do arquivo estas entradas de fato ocupam: cabecalho local
        //mais os dados. O que sobrar e lixo de trocas anteriores.
        usados := usados + TAM_LOCAL + nomeLen + leU32(central, p + 20);

        SetLength(bytesNome, nomeLen);

        if (nomeLen > 0) then
          Move(central[p + TAM_CENTRAL], bytesNome[0], nomeLen);

        nome := TEncoding.UTF8.GetString(bytesNome);
        nome := StringReplace(nome, PathDelim, '/', [rfReplaceAll]);

        if SameText(nome, nomeBusca) then
        begin
          //A entrada velha sai do diretorio: o arquivo ainda carrega os
          //bytes dela, mas ninguem mais a cita.
          achouEntrada := True;
        end
        else
        begin
          nomes.Add(nome);
          bloco.WriteBuffer(central[p], tamReg);
          Inc(quantasNovas);
        end;

        Inc(p, tamReg);
      end;

      if not achouEntrada or (p <> Integer(tamCentral)) then
        Exit;

      //Lixo demais: recusa, e a regravacao inteira de quem chama compacta.
      //A conta e aproximada por baixo (nao conta campo extra do cabecalho
      //local), o que so torna a compactacao um pouco mais frequente.
      if (fimOriginal - usados - Int64(tamCentral) - TAM_EOCD >
          LIMITE_DESPERDICIO) then
        Exit;

      //O conjunto tem de bater com o esperado. Entrada a mais ou a menos
      //significa que houve mudanca de arquivo, e isso e assunto da
      //regravacao inteira.
      nomes.Add(nomeBusca);
      nomes.Sort;

      if (nomes.Count <> esperadas.Count) then
        Exit;

      for i := 0 to esperadas.Count - 1 do
        if (nomes.IndexOf(StringReplace(Trim(esperadas[i]), PathDelim, '/',
                                        [rfReplaceAll])) < 0) then
          Exit;

      //Registro central da entrada nova.
      bytesNome := TEncoding.UTF8.GetBytes(nomeBusca);
      poeU32(bloco, ASSINATURA_CENTRAL);
      poeU16(bloco, 20);
      poeU16(bloco, 20);
      poeU16(bloco, 0);
      poeU16(bloco, 0);
      poeU16(bloco, hora);
      poeU16(bloco, data);
      poeU32(bloco, crc);
      poeU32(bloco, Length(dados));
      poeU32(bloco, Length(dados));
      poeU16(bloco, Length(bytesNome));
      poeU16(bloco, 0);
      poeU16(bloco, 0);
      poeU16(bloco, 0);
      poeU16(bloco, 0);
      poeU32(bloco, 0);
      poeU32(bloco, fimOriginal);
      bloco.WriteBuffer(bytesNome[0], Length(bytesNome));
      Inc(quantasNovas);

      //E o EOCD novo, que e o que faz tudo isto valer. O fim do diretorio
      //central e medido AQUI, antes de o EOCD comecar a ser escrito: medir
      //depois contaria os bytes do proprio EOCD no tamanho dele.
      fimCentral := fimOriginal + bloco.Size;

      poeU32(bloco, ASSINATURA_EOCD);
      poeU16(bloco, 0);
      poeU16(bloco, 0);
      poeU16(bloco, quantasNovas);
      poeU16(bloco, quantasNovas);
      poeU32(bloco, Cardinal(fimCentral - posCentral));
      poeU32(bloco, Cardinal(posCentral));
      poeU16(bloco, 0);

      if (bloco.Size > LIMITE_ACRESCIMO) or
         (fimOriginal + bloco.Size >= LIMITE_ZIP) then
        Exit;

      bytesBloco := bloco.Bytes;
      fluxo.Position := fimOriginal;
      fluxo.WriteBuffer(bytesBloco[0], Integer(bloco.Size));

      cresceu := Integer(bloco.Size);
      Result := True;
    finally
      nomes.Free;
      bloco.Free;
    end;
  finally
    fluxo.Free;
  end;
end;

end.
