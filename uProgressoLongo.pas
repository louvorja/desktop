unit uProgressoLongo;

//Janela de andamento para operacao que mexe em muitos bytes.
//
//Nasceu para o pacote da liturgia avulsa (.llja): com um video dentro, gravar
//ou extrair o pacote leva segundos, e antes disso o programa simplesmente
//ficava parado sem dizer nada. Medido no pacote de 307 MB do usuario.
//
//SO APARECE ACIMA DE UM TAMANHO (LIMIAR_PROGRESSO). A decisao e tomada aqui, a
//partir do total que o progresso informa, e NAO por quem chama medir arquivos
//antes: assim a regra existe num lugar so e vale para gravar, extrair e repor,
//que tem contas de total diferentes.
//
//NAO CHAMA Application.ProcessMessages, de proposito. Bombear mensagens aqui
//deixaria o operador clicar na liturgia no meio da gravacao, e o pedido de
//sincronizacao que esse clique gera seria DESCARTADO pela trava de reentrancia
//(fmMenu.sincronizaAvulsaNoPacote sai na hora quando sincronizandoAvulsa esta
//ligado) -- ou seja, a alteracao dele se perderia em silencio. Update() repinta
//sem atender a fila, que e exatamente o que esta janela precisa.
//
//Nao tem Cancelar: interromper a gravacao deixaria o pacote pela metade. O
//.tmp em que o fmMenu grava protege o pacote antigo, mas a alteracao se perde
//de qualquer forma, e um botao que promete menos do que parece e pior que
//nenhum.
//
//PORTE (secao 5b do CLAUDE.md): a janela e montada em codigo, sem .dfm, e usa
//so TForm, TLabel e TProgressBar, que existem iguais no LCL. Nao ha WinAPI
//nenhuma aqui. No porte muda a clausula uses.

interface

uses
  System.Classes, System.SysUtils, Vcl.Forms, Vcl.Controls, Vcl.StdCtrls,
  Vcl.ComCtrls, Vcl.Graphics;

const
  //Abaixo disto nenhuma janela aparece. 50 MB foi o pedido do usuario em
  //2026-12-10, depois de testar com um arquivo de 300 MB.
  LIMIAR_PROGRESSO = Int64(50) * 1024 * 1024;

  //Intervalo minimo entre repintes, em milissegundos. Um arquivo de 300 MB
  //gera ~5.000 avisos (o buffer de copia da RTL e de 60 KB); repintar em todos
  //custaria mais que a copia.
  MS_ENTRE_REPINTES = 60;

type
  TProgressoLongo = class
  private
    FJanela: TForm;
    FTitulo: TLabel;
    FNome: TLabel;
    FBarra: TProgressBar;
    FTexto: string;
    FUltimoRepinte: Cardinal;
    FUltimoNome: string;
    procedure cria;
  public
    constructor Create(const texto: string);
    destructor Destroy; override;

    //Assinatura igual a TProgressoLlja, de proposito: e passada direto como
    //retorno de chamada para gravaLlja, abreLlja e repoeDoPacote.
    procedure anda(const feito, total: Int64; const nome: string);
  end;

implementation

constructor TProgressoLongo.Create(const texto: string);
begin
  inherited Create;
  FTexto := texto;
  FUltimoRepinte := 0;
end;

destructor TProgressoLongo.Destroy;
begin
  //A janela pode nunca ter sido criada, e esse e o caso comum: pacote pequeno.
  FJanela.Free;
  inherited;
end;

procedure TProgressoLongo.cria;
begin
  FJanela := TForm.CreateNew(nil);
  FJanela.BorderStyle := bsDialog;
  FJanela.BorderIcons := [];
  FJanela.Position := poScreenCenter;

  //Em cima de tudo porque a projecao da musica e fsStayOnTop quando o
  //ckMusicaTopo esta ligado, e uma janela comum nasceria atras dela -- a
  //pendencia conhecida da secao 7 do CLAUDE.md. Aqui da para evitar.
  FJanela.FormStyle := fsStayOnTop;

  FJanela.ClientWidth := 430;
  FJanela.ClientHeight := 112;
  FJanela.Caption := 'LouvorJA';

  FTitulo := TLabel.Create(FJanela);
  FTitulo.Parent := FJanela;
  FTitulo.SetBounds(16, 16, FJanela.ClientWidth - 32, 17);
  FTitulo.Caption := FTexto;
  FTitulo.Font.Style := [fsBold];

  FNome := TLabel.Create(FJanela);
  FNome.Parent := FJanela;
  FNome.SetBounds(16, 38, FJanela.ClientWidth - 32, 17);
  FNome.Caption := '';

  FBarra := TProgressBar.Create(FJanela);
  FBarra.Parent := FJanela;
  FBarra.SetBounds(16, 66, FJanela.ClientWidth - 32, 20);
  FBarra.Min := 0;
  FBarra.Max := 1000;
  FBarra.Position := 0;

  FJanela.Show;
  FJanela.Update;
end;

procedure TProgressoLongo.anda(const feito, total: Int64; const nome: string);
var
  agora: Cardinal;
  posicao: Integer;
begin
  //Trabalho pequeno nao ganha janela. Repare que o teste e no TOTAL, nunca no
  //que ja foi feito: do contrario a janela apareceria no meio do caminho de
  //uma operacao que nem ia demorar.
  if (total < LIMIAR_PROGRESSO) then
    Exit;

  if (FJanela = nil) then
    cria;

  //TThread.GetTickCount e da RTL, nao a WinAPI. O 10.2 nao tem a versao de
  //64 bits; a subtracao de Cardinal da a volta certa quando o contador
  //estoura, entao o intervalo continua valendo. No FPC ha GetTickCount64.
  agora := TThread.GetTickCount;

  //Repinta quando passou o intervalo, quando trocou de arquivo, ou no fim.
  //Trocar de arquivo entra porque o nome na tela ficaria errado por mais
  //tempo que o aceitavel num pacote de muitos arquivos pequenos.
  if (agora - FUltimoRepinte < MS_ENTRE_REPINTES) and (nome = FUltimoNome) and
     (feito < total) then
    Exit;

  FUltimoRepinte := agora;
  FUltimoNome := nome;

  if (total > 0) then
    posicao := Round(feito / total * FBarra.Max)
  else
    posicao := 0;

  //A soma dos avisos pode passar do total: o TZipFile le a ultima sobra do
  //buffer e o total e uma estimativa em passadas. Barra travada no fim e
  //melhor que barra que volta.
  if (posicao > FBarra.Max) then
    posicao := FBarra.Max;

  FBarra.Position := posicao;
  FNome.Caption := nome;

  //Update, nao ProcessMessages -- ver o cabecalho da unit.
  FJanela.Update;
end;

end.
