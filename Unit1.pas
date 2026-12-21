// ******************************************************************************
// System : Configurator
// Module : Shopreme
// Purpose: Modify Shopreme configuration for HHT
// Author : Shaun (Bill) Henderson, 2026
// ******************************************************************************
unit Unit1;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Classes,
  System.Generics.Collections, System.JSON, System.IOUtils, System.UITypes,
  System.Zip,
  JsonEditorModel,
  Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.Menus, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Imaging.pngimage;

type
  TForm1 = class(TForm)
    MainMenu1: TMainMenu;
    mnuFile: TMenuItem;
    mnuOpen: TMenuItem;
    mnuSave: TMenuItem;
    tvAppStyleConfig: TTreeView;
    tvUnlockStation: TTreeView;
    ListBox1: TListBox;
    Image1: TImage;
    Button1: TButton;
    Label1: TLabel;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure mnuOpenClick(Sender: TObject);
    procedure mnuSaveClick(Sender: TObject);
    procedure FindClick(Sender: TObject);
    procedure EditValueClick(Sender: TObject);
    procedure AddArrayItemClick(Sender: TObject);
    procedure DeleteArrayItemClick(Sender: TObject);
    procedure TreeViewMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure TreeViewEnter(Sender: TObject);
    procedure TreeViewCustomDrawItem(Sender: TCustomTreeView; Node: TTreeNode;
      State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure PopupMenuPopup(Sender: TObject);
    procedure ListBox1Click(Sender: TObject);
    procedure LoadNewClick(Sender: TObject);
  private
    FTreeView: TTreeView;
    FLoadingPanel: TPanel;
    FLoadingLabel: TLabel;
    FLoadingProgress: TProgressBar;
    FPopupMenu: TPopupMenu;
    FEditValueMenuItem: TMenuItem;
    FAddArrayItemMenuItem: TMenuItem;
    FDeleteArrayItemMenuItem: TMenuItem;
    FFindMenuItem: TMenuItem;
    FEditorRoot: TJsonEditorNode;
    FJsonDocument: TJSONValue;
    FCurrentFile: string;
    FAppStyleEditorRoot: TJsonEditorNode;
    FAppStyleJsonDocument: TJSONValue;
    FAppStyleCurrentFile: string;
    FUnlockStationEditorRoot: TJsonEditorNode;
    FUnlockStationJsonDocument: TJSONValue;
    FUnlockStationCurrentFile: string;
    FWorkingDirectory: string;
    FArchiveFile: string;
    FTotalTreeNodes: Int64;
    FBuiltTreeNodes: Int64;
    procedure ActivateTreeView(ATreeView: TTreeView);
    procedure StoreActiveEditor;
    procedure ClearEditor(AFreeDataInBackground: Boolean = False);
    procedure UpdateCaption;
    procedure LoadWorkspace(const ADirectory: string);
    procedure SaveWorkspaceFiles;
    procedure PopulateImageList(const ADirectory: string);
    function CountTreeNodes(ANode: TJsonEditorNode): Int64;
    procedure BuildTreeNode(ANode: TJsonEditorNode; AParent: TTreeNode);
    function FindNode(ANode: TJsonEditorNode; const AText: string; ASearchKeys: Boolean): TJsonEditorNode;
    function SelectedNode: TJsonEditorNode;
    procedure LoadJson(const AFileName: string);
    procedure RefreshEditor(var ADocument: TJSONValue);
  end;

var
  Form1: TForm1;

const
  CURLY_BRACE = '{}'; //denotes an object
  SQUARE_BRACKET = '[]'; //denotes an array
  STRING_TEXT = '""'; //denotes a string
  MAX_INITIAL_ROOT_CHILDREN = 500; //if there is LESS than this number, auto open the first node

implementation

{$R *.dfm}

procedure TForm1.FormCreate(Sender: TObject);
var
  MenuItem: TMenuItem;
  EditMenu: TMenuItem;
begin
  Caption := 'Shopreme configurator';
  Position := poScreenCenter;
  ClientWidth := 960;
  ClientHeight := 680;

  FTreeView := tvUnlockStation;
  tvUnlockStation.ReadOnly := True;
  tvUnlockStation.HideSelection := False;
  tvUnlockStation.ShowButtons := True;
  tvUnlockStation.ShowLines := True;
  tvUnlockStation.ShowRoot := True;
  tvUnlockStation.OnEnter := TreeViewEnter;
  tvUnlockStation.OnMouseDown := TreeViewMouseDown;
  tvUnlockStation.OnCustomDrawItem := TreeViewCustomDrawItem;
  tvUnlockStation.OnDblClick := EditValueClick;

  tvAppStyleConfig.ReadOnly := True;
  tvAppStyleConfig.HideSelection := False;
  tvAppStyleConfig.ShowButtons := True;
  tvAppStyleConfig.ShowLines := True;
  tvAppStyleConfig.ShowRoot := True;
  tvAppStyleConfig.OnEnter := TreeViewEnter;
  tvAppStyleConfig.OnMouseDown := TreeViewMouseDown;
  tvAppStyleConfig.OnCustomDrawItem := TreeViewCustomDrawItem;
  tvAppStyleConfig.OnDblClick := EditValueClick;

  EditMenu := TMenuItem.Create(MainMenu1);
  EditMenu.Caption := '&Edit';
  MainMenu1.Items.Add(EditMenu);

  FFindMenuItem := TMenuItem.Create(EditMenu);
  FFindMenuItem.Caption := '&Find...';
  FFindMenuItem.ShortCut := ShortCut(Ord('F'), [ssCtrl]);
  FFindMenuItem.OnClick := FindClick;
  FFindMenuItem.Enabled := False;
  EditMenu.Add(FFindMenuItem);

  FPopupMenu := TPopupMenu.Create(Self);
  FPopupMenu.OnPopup := PopupMenuPopup;
  tvUnlockStation.PopupMenu := FPopupMenu;
  tvAppStyleConfig.PopupMenu := FPopupMenu;

  FEditValueMenuItem := TMenuItem.Create(FPopupMenu);
  FEditValueMenuItem.Caption := 'Edit value...';
  FEditValueMenuItem.OnClick := EditValueClick;
  FPopupMenu.Items.Add(FEditValueMenuItem);

  MenuItem := TMenuItem.Create(FPopupMenu);
  MenuItem.Caption := '-';
  FPopupMenu.Items.Add(MenuItem);

  FAddArrayItemMenuItem := TMenuItem.Create(FPopupMenu);
  FAddArrayItemMenuItem.Caption := 'Add array item...';
  FAddArrayItemMenuItem.OnClick := AddArrayItemClick;
  FPopupMenu.Items.Add(FAddArrayItemMenuItem);

  FDeleteArrayItemMenuItem := TMenuItem.Create(FPopupMenu);
  FDeleteArrayItemMenuItem.Caption := 'Delete array item';
  FDeleteArrayItemMenuItem.OnClick := DeleteArrayItemClick;
  FPopupMenu.Items.Add(FDeleteArrayItemMenuItem);

  FLoadingPanel := TPanel.Create(Self);
  FLoadingPanel.Parent := Self;
  FLoadingPanel.Visible := False;
  FLoadingPanel.BevelOuter := bvRaised;
  FLoadingPanel.Color := clInfoBk;
  FLoadingPanel.SetBounds(0, 0, 360, 48);

  FLoadingLabel := TLabel.Create(FLoadingPanel);
  FLoadingLabel.Parent := FLoadingPanel;
  FLoadingLabel.SetBounds(8, 8, 344, 32);
  FLoadingLabel.Alignment := taCenter;
  FLoadingLabel.Layout := tlCenter;
  FLoadingLabel.AutoSize := False;
  FLoadingLabel.Font.Style := [fsBold];
  FLoadingLabel.Caption := 'Please wait while loading...';

  FLoadingProgress := TProgressBar.Create(FLoadingPanel);
  FLoadingProgress.Parent := FLoadingPanel;
  FLoadingProgress.SetBounds(16, 54, 328, 16);
  FLoadingProgress.Min := 0;
  FLoadingProgress.Max := 100;
  FLoadingProgress.Visible := False;

  tvAppStyleConfig.Items.Clear;
  tvUnlockStation.Items.Clear;
  ListBox1.Items.Clear;
  ListBox1.Sorted := True;
  ListBox1.OnClick := ListBox1Click;
  Button1.OnClick := LoadNewClick;
  Image1.Picture.Graphic := nil;
  Label1.Caption := '';

  FWorkingDirectory := TPath.Combine(TPath.GetTempPath,
    'Shopreme-configurator-' + TPath.GetRandomFileName);
  TDirectory.CreateDirectory(FWorkingDirectory);
end;

procedure TForm1.FormDestroy(Sender: TObject);
begin
  if FWorkingDirectory <> '' then
    try
      TDirectory.Delete(FWorkingDirectory, True);
    except
      on E: Exception do
        MessageDlg('Could not remove the temporary workspace:' +
          sLineBreak + E.Message, mtWarning, [mbOK], 0);
    end;
end;

procedure TForm1.ClearEditor(AFreeDataInBackground: Boolean);
var
  OldEditorRoot: TJsonEditorNode;
  OldJsonDocument: TJSONValue;
  CleanupThread: TThread;
begin
  StoreActiveEditor;
  FTreeView.Items.BeginUpdate;
  try
    FTreeView.Items.Clear;
  finally
    FTreeView.Items.EndUpdate;
  end;
  if FFindMenuItem <> nil then
    FFindMenuItem.Enabled := False;

  OldEditorRoot := FEditorRoot;
  FEditorRoot := nil;
  OldJsonDocument := FJsonDocument;
  FJsonDocument := nil;
  FCurrentFile := '';
  UpdateCaption;
  StoreActiveEditor;

  if AFreeDataInBackground and
    ((OldEditorRoot <> nil) or (OldJsonDocument <> nil)) then
  begin
    try
      CleanupThread := TThread.CreateAnonymousThread(
        procedure
        begin
          OldEditorRoot.Free;
          OldJsonDocument.Free;
        end);
      try
        CleanupThread.Start;
      except
        CleanupThread.Free;
        raise;
      end;

    except
      OldEditorRoot.Free;
      OldJsonDocument.Free;
      raise;
    end;
  end
  else
  begin
    OldEditorRoot.Free;
    OldJsonDocument.Free;
  end;
end;

procedure TForm1.StoreActiveEditor;
begin
  if FTreeView = tvAppStyleConfig then
  begin
    FAppStyleEditorRoot := FEditorRoot;
    FAppStyleJsonDocument := FJsonDocument;
    FAppStyleCurrentFile := FCurrentFile;
  end
  else if FTreeView = tvUnlockStation then
  begin
    FUnlockStationEditorRoot := FEditorRoot;
    FUnlockStationJsonDocument := FJsonDocument;
    FUnlockStationCurrentFile := FCurrentFile;
  end;
end;

procedure TForm1.ActivateTreeView(ATreeView: TTreeView);
begin
  if (ATreeView = nil) or (ATreeView = FTreeView) then
    Exit;

  StoreActiveEditor;
  FTreeView := ATreeView;
  if FTreeView = tvAppStyleConfig then
  begin
    FEditorRoot := FAppStyleEditorRoot;
    FJsonDocument := FAppStyleJsonDocument;
    FCurrentFile := FAppStyleCurrentFile;
    FAppStyleEditorRoot := nil;
    FAppStyleJsonDocument := nil;
    FAppStyleCurrentFile := '';
  end
  else if FTreeView = tvUnlockStation then
  begin
    FEditorRoot := FUnlockStationEditorRoot;
    FJsonDocument := FUnlockStationJsonDocument;
    FCurrentFile := FUnlockStationCurrentFile;
    FUnlockStationEditorRoot := nil;
    FUnlockStationJsonDocument := nil;
    FUnlockStationCurrentFile := '';
  end;

  FFindMenuItem.Enabled := FEditorRoot <> nil;
  UpdateCaption;
end;

procedure TForm1.UpdateCaption;
begin
  if FArchiveFile <> '' then
    Caption := 'Shopreme configurator - ' + ExtractFileName(FArchiveFile)
  else
    Caption := 'Shopreme configurator';
end;

procedure TForm1.PopulateImageList(const ADirectory: string);
var
  FileName: string;
  RelativeName: string;
begin
  ListBox1.Items.BeginUpdate;
  try
    ListBox1.Clear;
    for FileName in TDirectory.GetFiles(ADirectory, '*.png',
      TSearchOption.soAllDirectories) do
    begin
      RelativeName := ExtractRelativePath(
        IncludeTrailingPathDelimiter(ExpandFileName(ADirectory)),
        ExpandFileName(FileName));
      ListBox1.Items.Add(RelativeName);
    end;
  finally
    ListBox1.Items.EndUpdate;
  end;

  Image1.Picture.Graphic := nil;
  Label1.Caption := '';
end;

procedure TForm1.ListBox1Click(Sender: TObject);
var
  ImageFile: string;
begin
  if (ListBox1.ItemIndex < 0) or (FWorkingDirectory = '') then
    Exit;

  ImageFile := TPath.Combine(FWorkingDirectory,
    ListBox1.Items[ListBox1.ItemIndex]);
  Image1.Picture.Graphic := nil;
  Label1.Caption := '';
  try
    Image1.Picture.LoadFromFile(ImageFile);
    if Image1.Picture.Graphic <> nil then
      Label1.Caption := Format('Width: %dpx Height: %dpx',
        [Image1.Picture.Width, Image1.Picture.Height]);
  except
    on E: Exception do
      MessageDlg('Could not load the selected PNG:' + sLineBreak +
        E.Message, mtError, [mbOK], 0);
  end;
end;

procedure TForm1.LoadNewClick(Sender: TObject);
var
  Dialog: TOpenDialog;
  PNG: TPNGImage;
  DestinationFile: string;
begin
  if ListBox1.ItemIndex < 0 then
  begin
    MessageDlg('Select an image to replace.', mtInformation, [mbOK], 0);
    Exit;
  end;

  if FWorkingDirectory = '' then
  begin
    MessageDlg('Open a workspace before loading an image.', mtInformation,
      [mbOK], 0);
    Exit;
  end;

  Dialog := TOpenDialog.Create(Self);
  try
    try
      Dialog.Filter := 'PNG files (*.png)|*.png';
      Dialog.DefaultExt := 'png';
      Dialog.Options := Dialog.Options + [ofFileMustExist];
      if not Dialog.Execute then
        Exit;

      DestinationFile := TPath.Combine(FWorkingDirectory,
        ListBox1.Items[ListBox1.ItemIndex]);
      PNG := TPNGImage.Create;
      try
        PNG.LoadFromFile(Dialog.FileName);
        TFile.Copy(Dialog.FileName, DestinationFile, True);
      finally
        PNG.Free;
      end;

      ListBox1Click(ListBox1);
    except
      on E: Exception do
        MessageDlg('Could not replace the selected PNG:' + sLineBreak +
          E.Message, mtError, [mbOK], 0);
    end;
  finally
    Dialog.Free;
  end;
end;

procedure TForm1.LoadWorkspace(const ADirectory: string);
var
  PreviousTreeView: TTreeView;
  AppStyleFile: string;
  UnlockStationFile: string;
  Parsed: TJSONValue;
begin
  AppStyleFile := TPath.Combine(ADirectory, 'appstyleconfig.json');
  UnlockStationFile := TPath.Combine(ADirectory,
    'unlockingstation-appstyleconfig.json');
  if not TFile.Exists(AppStyleFile) or not TFile.Exists(UnlockStationFile) then
    raise Exception.Create(
      'The ZIP must contain appstyleconfig.json and ' +
      'unlockingstation-appstyleconfig.json in its root folder.');

  Parsed := TJSONObject.ParseJSONValue(
    TFile.ReadAllText(UnlockStationFile, TEncoding.UTF8));
  if Parsed = nil then
    raise Exception.Create('The Unlocking Station configuration is invalid.');
  Parsed.Free;
  Parsed := TJSONObject.ParseJSONValue(
    TFile.ReadAllText(AppStyleFile, TEncoding.UTF8));
  if Parsed = nil then
    raise Exception.Create('The AppStyle configuration is invalid.');
  Parsed.Free;

  PreviousTreeView := FTreeView;
  try
    ActivateTreeView(tvUnlockStation);
    LoadJson(UnlockStationFile);
    ActivateTreeView(tvAppStyleConfig);
    LoadJson(AppStyleFile);
  finally
    ActivateTreeView(PreviousTreeView);
  end;
end;

procedure TForm1.SaveWorkspaceFiles;
begin
  if FTreeView = tvAppStyleConfig then
  begin
    if FEditorRoot <> nil then
      SaveJsonFile(FEditorRoot, FCurrentFile);
    if FUnlockStationEditorRoot <> nil then
      SaveJsonFile(FUnlockStationEditorRoot, FUnlockStationCurrentFile);
  end
  else
  begin
    if FEditorRoot <> nil then
      SaveJsonFile(FEditorRoot, FCurrentFile);
    if FAppStyleEditorRoot <> nil then
      SaveJsonFile(FAppStyleEditorRoot, FAppStyleCurrentFile);
  end;
end;

function TForm1.FindNode(ANode: TJsonEditorNode; const AText: string; ASearchKeys: Boolean): TJsonEditorNode;
var
  Child: TJsonEditorNode;
  SearchText: string;
  SearchValue: string;
begin
  Result := nil;
  SearchText := UpperCase(AText);

  if ASearchKeys then
  begin
    if (ANode.Key <> '') and
      (Pos(SearchText, UpperCase(ANode.Key)) > 0) then
      Exit(ANode);
  end
  else if not ((ANode.Source is TJSONObject) or
    (ANode.Source is TJSONArray)) then
  begin
    if ANode.Source is TJSONString then
      SearchValue := TJSONString(ANode.Source).Value
    else
      SearchValue := ANode.ValueText;

    if Pos(SearchText, UpperCase(SearchValue)) > 0 then
      Exit(ANode);
  end;

  for Child in ANode.Children do
  begin
    Result := FindNode(Child, AText, ASearchKeys);
    if Result <> nil then
      Exit;
  end;
end;

function TForm1.CountTreeNodes(ANode: TJsonEditorNode): Int64;
var
  Child: TJsonEditorNode;
begin
  Result := 1;
  for Child in ANode.Children do
    Inc(Result, CountTreeNodes(Child));
end;

procedure TForm1.BuildTreeNode(ANode: TJsonEditorNode; AParent: TTreeNode);
var
  TreeNode: TTreeNode;
  Child: TJsonEditorNode;
  DisplayName: string;
  ProgressPercent: Integer;
const
  DUMMY_TEXT: TArray<string> = ['Building tree', 'Please wait', 'Loading', 'Eating RAM', 'Crunching numbers', 'Almost done', 'Getting there', 'Hang tight', 'Working hard', 'Processing', 'Discombobulating'];
begin
  if AParent = nil then
    if ANode.Source is TJSONObject then
      DisplayName := CURLY_BRACE
    else if ANode.Source is TJSONArray then
      DisplayName := SQUARE_BRACKET
    else
      DisplayName := ANode.ValueText
  else if ANode.Source is TJSONObject then
    DisplayName := ANode.Key + ': ' + CURLY_BRACE
  else if ANode.Source is TJSONArray then
    DisplayName := ANode.Key + ': ' + SQUARE_BRACKET
  else
    DisplayName := ANode.Key + ': ' + ANode.ValueText;

  TreeNode := FTreeView.Items.AddChild(AParent, DisplayName);
  TreeNode.Data := ANode;

  if FLoadingPanel.Visible and (FTotalTreeNodes > 0) then
  begin
    Inc(FBuiltTreeNodes);
    ProgressPercent := Trunc((FBuiltTreeNodes * 100.0) / FTotalTreeNodes);
    if ProgressPercent > 99 then
      ProgressPercent := 99;

    if (ProgressPercent >= FLoadingProgress.Position + 10) or
      (ProgressPercent = 99) then
    begin
      FLoadingProgress.Position := ProgressPercent;
      FLoadingLabel.Caption := Format('%s: %d%%', [DUMMY_TEXT[random(Length(DUMMY_TEXT))], ProgressPercent]);
      FLoadingPanel.Update;
    end;
  end;

  for Child in ANode.Children do
    BuildTreeNode(Child, TreeNode);
end;

procedure TForm1.FindClick(Sender: TObject);
var
  FindForm: TForm;
  FindLabel: TLabel;
  FindEdit: TEdit;
  SearchInGroup: TRadioGroup;
  FindButton: TButton;
  CancelButton: TButton;
  Match: TJsonEditorNode;
  TreeNode: TTreeNode;
  Ancestor: TTreeNode;
  SearchText: string;
  I: Integer;
begin
  if FEditorRoot = nil then
  begin
    MessageDlg('Open a JSON file before searching.', mtInformation, [mbOK], 0);
    Exit;
  end;

  FindForm := TForm.CreateNew(Self);
  try
    FindForm.Caption := 'Find';
    FindForm.BorderStyle := bsDialog;
    FindForm.Position := poOwnerFormCenter;
    FindForm.ClientWidth := 360;
    FindForm.ClientHeight := 184;

    FindLabel := TLabel.Create(FindForm);
    FindLabel.Parent := FindForm;
    FindLabel.Caption := 'Search for:';
    FindLabel.SetBounds(16, 12, 328, 18);

    FindEdit := TEdit.Create(FindForm);
    FindEdit.Parent := FindForm;
    FindEdit.SetBounds(16, 32, 328, 24);
    FindEdit.Anchors := [akLeft, akTop, akRight];

    SearchInGroup := TRadioGroup.Create(FindForm);
    SearchInGroup.Parent := FindForm;
    SearchInGroup.Caption := 'Search in';
    SearchInGroup.Items.Add('Keys');
    SearchInGroup.Items.Add('Values');
    SearchInGroup.ItemIndex := 0;
    SearchInGroup.Columns := 2;
    SearchInGroup.SetBounds(16, 64, 328, 56);
    SearchInGroup.Anchors := [akLeft, akTop, akRight];

    FindButton := TButton.Create(FindForm);
    FindButton.Parent := FindForm;
    FindButton.Caption := '&Find';
    FindButton.ModalResult := mrOk;
    FindButton.Default := True;
    FindButton.SetBounds(176, 144, 80, 26);
    FindButton.Anchors := [akRight, akBottom];

    CancelButton := TButton.Create(FindForm);
    CancelButton.Parent := FindForm;
    CancelButton.Caption := 'Cancel';
    CancelButton.ModalResult := mrCancel;
    CancelButton.Cancel := True;
    CancelButton.SetBounds(264, 144, 80, 26);
    CancelButton.Anchors := [akRight, akBottom];

    FindForm.ActiveControl := FindEdit;
    if FindForm.ShowModal <> mrOk then
      Exit;

    SearchText := Trim(FindEdit.Text);
    if SearchText = '' then
    begin
      MessageDlg('Enter text to search for.', mtInformation, [mbOK], 0);
      Exit;
    end;

    Match := FindNode(FEditorRoot, SearchText,
      SearchInGroup.ItemIndex = 0);
    if Match = nil then
    begin
      if SearchInGroup.ItemIndex = 0 then
        MessageDlg('No matching key was found.', mtInformation, [mbOK], 0)
      else
        MessageDlg('No matching value was found.', mtInformation, [mbOK], 0);
      Exit;
    end;

    TreeNode := nil;
    for I := 0 to FTreeView.Items.Count - 1 do
      if FTreeView.Items[I].Data = Match then
      begin
        TreeNode := FTreeView.Items[I];
        Break;
      end;

    if TreeNode = nil then
      raise Exception.Create('Could not locate the matching tree item.');

    Ancestor := TreeNode.Parent;
    while Ancestor <> nil do
    begin
      Ancestor.Expand(False);
      Ancestor := Ancestor.Parent;
    end;

    FTreeView.Selected := TreeNode;
  finally
    FindForm.Free;
  end;
end;

function TForm1.SelectedNode: TJsonEditorNode;
begin
  Result := nil;
  if (FTreeView.Selected <> nil) and (FTreeView.Selected.Data <> nil) then
    Result := TJsonEditorNode(FTreeView.Selected.Data);
end;

procedure TForm1.RefreshEditor(var ADocument: TJSONValue);
var
  NewRoot: TJsonEditorNode;
  CurrentFile: string;
  Installed: Boolean;
begin
  NewRoot := nil;
  Installed := False;
  CurrentFile := FCurrentFile;

  try
    NewRoot := JsonEditorModel.CreateEditorNode(ADocument, '');
    ClearEditor;
    FEditorRoot := NewRoot;
    NewRoot := nil;
    FJsonDocument := ADocument;
    ADocument := nil;
    Installed := True;
    FTreeView.Items.BeginUpdate;

    try
      BuildTreeNode(FEditorRoot, nil);
      if FEditorRoot.Children.Count <= MAX_INITIAL_ROOT_CHILDREN then
        FTreeView.Items[0].Expand(False);
    finally
      FTreeView.Items.EndUpdate;
    end;

    FCurrentFile := CurrentFile;
    FFindMenuItem.Enabled := True;
    UpdateCaption;
  except
    NewRoot.Free;

    if Installed then
      ClearEditor;

    raise;
  end;
end;

procedure TForm1.LoadJson(const AFileName: string);
var
  Parsed: TJSONValue;
  NewRoot: TJsonEditorNode;
  Installed: Boolean;
begin
  Parsed := TJSONObject.ParseJSONValue(TFile.ReadAllText(AFileName, TEncoding.UTF8));
  if Parsed = nil then
    raise Exception.Create('The file does not contain valid JSON.');

  NewRoot := nil;
  Installed := False;

  try
    NewRoot := JsonEditorModel.CreateEditorNode(Parsed, '');
    FTotalTreeNodes := CountTreeNodes(NewRoot);
    if FEditorRoot <> nil then
    begin
      FLoadingLabel.Caption := 'Replacing previous document...';
      FLoadingPanel.Update;
    end;

    ClearEditor(True);
    FEditorRoot := NewRoot;
    NewRoot := nil;
    FJsonDocument := Parsed;
    Parsed := nil;
    Installed := True;
    FBuiltTreeNodes := 0;
    FLoadingProgress.Position := 0;
    FLoadingLabel.Caption := 'Building tree: 0%';
    FLoadingProgress.Visible := True;
    FLoadingPanel.SetBounds((ClientWidth - FLoadingPanel.Width) div 2, (ClientHeight - 84) div 2, FLoadingPanel.Width, 84);
    FLoadingPanel.Repaint;
    FTreeView.Items.BeginUpdate;

    try
      BuildTreeNode(FEditorRoot, nil);
      FLoadingLabel.Caption := 'Finalizing...';
      FLoadingPanel.Update;
      if FEditorRoot.Children.Count <= MAX_INITIAL_ROOT_CHILDREN then
        FTreeView.Items[0].Expand(False);
    finally
      FTreeView.Items.EndUpdate;
    end;

    FCurrentFile := AFileName;
    FFindMenuItem.Enabled := True;
    UpdateCaption;
  except
    NewRoot.Free;
    Parsed.Free;

    if Installed then
      ClearEditor(True);

    raise;
  end;
end;

procedure TForm1.TreeViewMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  TreeNode: TTreeNode;
begin
  ActivateTreeView(Sender as TTreeView);
  if Button = mbRight then
  begin
    TreeNode := FTreeView.GetNodeAt(X, Y);

    if TreeNode <> nil then
      FTreeView.Selected := TreeNode;
  end;
end;

procedure TForm1.TreeViewEnter(Sender: TObject);
begin
  ActivateTreeView(Sender as TTreeView);
end;

procedure TForm1.TreeViewCustomDrawItem(Sender: TCustomTreeView; Node: TTreeNode; State: TCustomDrawState; var DefaultDraw: Boolean);
var
  JsonNode: TJsonEditorNode;
begin
  DefaultDraw := True;
  if (Node = nil) or (Node.Data = nil) or (cdsSelected in State) then
    Exit;

  JsonNode := TJsonEditorNode(Node.Data);
  if JsonNode.Source is TJSONNumber then
    Sender.Canvas.Font.Color := clPurple
  else if JsonNode.Source is TJSONString then
    Sender.Canvas.Font.Color := clBlue
  else if JsonNode.Source is TJSONBool then
    if TJSONBool(JsonNode.Source).AsBoolean then
      Sender.Canvas.Font.Color := clGreen
    else
      Sender.Canvas.Font.Color := clRed;
end;

procedure TForm1.PopupMenuPopup(Sender: TObject);
var
  Node: TJsonEditorNode;
  TreeNode: TTreeNode;
begin
  Node := SelectedNode;
  FEditValueMenuItem.Enabled := (Node <> nil) and ((Node.Source is TJSONString) or (Node.Source is TJSONNumber) or (Node.Source is TJSONBool));
  FAddArrayItemMenuItem.Enabled := (Node <> nil) and (Node.Source is TJSONArray);

  TreeNode := FTreeView.Selected;
  FDeleteArrayItemMenuItem.Enabled := (TreeNode <> nil) and (TreeNode.Parent <> nil) and (TreeNode.Parent.Data <> nil) and (TJsonEditorNode(TreeNode.Parent.Data).Source is TJSONArray);
end;

procedure TForm1.EditValueClick(Sender: TObject);
var
  Node: TJsonEditorNode;
  JsonText: string;
  UpdatedDocument: TJSONValue;
begin
  Node := SelectedNode;

  if 
    (Node = nil) or 
    not (
      (Node.Source is TJSONString) or 
      (Node.Source is TJSONNumber) or 
      (Node.Source is TJSONBool)
    ) 
  then
    Exit;

  JsonText := Node.ValueText;

  if not InputQuery('Edit JSON value', 'Enter a JSON value of the same type:', JsonText) then
    Exit;

  UpdatedDocument := nil;
  try
    UpdatedDocument := BuildJsonWithValue(FEditorRoot, Node, JsonText);
    RefreshEditor(UpdatedDocument);
  except
    on E: Exception do
      MessageDlg('Could not edit the value:' + sLineBreak + E.Message, mtError, [mbOK], 0);
  end;

  UpdatedDocument.Free;
end;

procedure TForm1.AddArrayItemClick(Sender: TObject);
var
  ArrayNode: TJsonEditorNode;
  JsonText: string;
  UpdatedDocument: TJSONValue;
begin
  ArrayNode := SelectedNode;

  if (ArrayNode = nil) or not (ArrayNode.Source is TJSONArray) then
    Exit;

  JsonText := STRING_TEXT;

  if not InputQuery('Add array item', 'Enter a JSON value:', JsonText) then
    Exit;

  UpdatedDocument := nil;
  try
    UpdatedDocument := BuildJsonWithArrayItem(FEditorRoot, ArrayNode, JsonText);
    RefreshEditor(UpdatedDocument);
  except
    on E: Exception do
      MessageDlg('Could not add the array item:' + sLineBreak + E.Message, mtError, [mbOK], 0);
  end;
  UpdatedDocument.Free;
end;

procedure TForm1.DeleteArrayItemClick(Sender: TObject);
var
  TreeNode: TTreeNode;
  ArrayNode: TJsonEditorNode;
  ItemNode: TJsonEditorNode;
  I: Integer;
  ItemIndex: Integer;
  UpdatedDocument: TJSONValue;
begin
  TreeNode := FTreeView.Selected;

  if 
    (TreeNode = nil) or 
    (TreeNode.Parent = nil) or
    (TreeNode.Parent.Data = nil) 
  then
    Exit;

  ArrayNode := TJsonEditorNode(TreeNode.Parent.Data);
  ItemNode := SelectedNode;

  if not (ArrayNode.Source is TJSONArray) then
    Exit;

  UpdatedDocument := nil;
  try
    ItemIndex := -1;
    for I := 0 to ArrayNode.Children.Count - 1 do
      if ArrayNode.Children[I] = ItemNode then
      begin
        ItemIndex := I;
        Break;
      end;

    if ItemIndex < 0 then
      raise Exception.Create('Could not locate the selected array item.');

    UpdatedDocument := BuildJsonWithoutArrayItem(FEditorRoot, ArrayNode, ItemIndex);
    RefreshEditor(UpdatedDocument);
  except
    on E: Exception do
      MessageDlg('Could not delete the array item:' + sLineBreak + E.Message, mtError, [mbOK], 0);
  end;
  UpdatedDocument.Free;
end;

procedure TForm1.mnuOpenClick(Sender: TObject);
var
  Dialog: TOpenDialog;
  Archive: TZipFile;
  PreviousCursor: TCursor;
  PreviousLabelVisible: Boolean;
  StagingDirectory: string;
  OldDirectory: string;
  EntryName: string;
  UnicodeEntryName: string;
  EntryPath: string;
  RootPrefix: string;
  Header: TZipHeader;
  I: Integer;
begin
  Dialog := TOpenDialog.Create(Self);
  try
    Dialog.Filter := 'ZIP files (*.zip)|*.zip';
    Dialog.DefaultExt := 'zip';

    if Dialog.Execute then
    begin
      PreviousCursor := Screen.Cursor;
      PreviousLabelVisible := Label1.Visible;
      StagingDirectory := TPath.Combine(TPath.GetTempPath,
        'Shopreme-configurator-' + TPath.GetRandomFileName);
      try
        try
          Screen.Cursor := crHourGlass;
          Label1.Visible := False;
          FLoadingLabel.Caption := 'Extracting and preparing ZIP...';
          FLoadingProgress.Visible := False;
          FLoadingPanel.SetBounds((ClientWidth - FLoadingPanel.Width) div 2,
            (ClientHeight - FLoadingPanel.Height) div 2,
            FLoadingPanel.Width, FLoadingPanel.Height);
          FLoadingPanel.Visible := True;
          FLoadingPanel.BringToFront;
          FLoadingPanel.Repaint;
          TDirectory.CreateDirectory(StagingDirectory);

          Archive := TZipFile.Create;
          try
            Archive.Open(Dialog.FileName, zmRead);
            RootPrefix := IncludeTrailingPathDelimiter(
              TPath.GetFullPath(StagingDirectory));
            for I := 0 to Archive.FileCount - 1 do
            begin
              Header := Archive.FileInfo[I];
              EntryName := Archive.FileNames[I];
              if TZipFile.GetUTF8PathFromExtraField(Header, UnicodeEntryName) then
                EntryName := UnicodeEntryName;
              EntryName := StringReplace(EntryName, '/', '\', [rfReplaceAll]);
              if (EntryName = '') or (Pos(':', EntryName) > 0) or
                (Pos(#0, EntryName) > 0) or
                (TFileAttribute.faSymLink in Header.FileAttributes) then
                raise Exception.Create('The ZIP contains an unsafe entry.');

              EntryPath := TPath.GetFullPath(
                TPath.Combine(StagingDirectory, EntryName));
              if not SameText(Copy(EntryPath, 1, Length(RootPrefix)),
                RootPrefix) then
                raise Exception.Create('The ZIP contains an unsafe entry.');
            end;
            Archive.ExtractAll(StagingDirectory);
          finally
            Archive.Free;
          end;

          LoadWorkspace(StagingDirectory);
          PopulateImageList(StagingDirectory);
          OldDirectory := FWorkingDirectory;
          FWorkingDirectory := StagingDirectory;
          StagingDirectory := '';
          FArchiveFile := Dialog.FileName;
          UpdateCaption;
          try
            TDirectory.Delete(OldDirectory, True);
          except
            on E: Exception do
              MessageDlg('The ZIP was opened, but the previous temporary ' +
                'workspace could not be removed:' + sLineBreak + E.Message,
                mtWarning, [mbOK], 0);
          end;
        except
          on E: Exception do
            MessageDlg('Could not open the ZIP file:' + sLineBreak +
              E.Message, mtError, [mbOK], 0);
        end;
      finally
        if StagingDirectory <> '' then
          try
            if TDirectory.Exists(StagingDirectory) then
              TDirectory.Delete(StagingDirectory, True);
          except
            on E: Exception do
              MessageDlg('Could not remove the temporary workspace:' +
                sLineBreak + E.Message, mtWarning, [mbOK], 0);
          end;
        Label1.Visible := PreviousLabelVisible;
        FLoadingPanel.Visible := False;
        Screen.Cursor := PreviousCursor;
      end;
    end;
  finally
    Dialog.Free;
  end;
end;

procedure TForm1.mnuSaveClick(Sender: TObject);
var
  Dialog: TSaveDialog;
  TargetFile: string;
begin
  if (FEditorRoot = nil) or (FWorkingDirectory = '') then
  begin
    MessageDlg('Open a workspace before saving.', mtInformation, [mbOK], 0);
    Exit;
  end;

  TargetFile := FArchiveFile;
  if TargetFile = '' then
  begin
    Dialog := TSaveDialog.Create(Self);
    try
      Dialog.Filter := 'ZIP files (*.zip)|*.zip';
      Dialog.DefaultExt := 'zip';

      if not Dialog.Execute then
        Exit;

      TargetFile := Dialog.FileName;
    finally
      Dialog.Free;
    end;
  end;

  try
    SaveWorkspaceFiles;
    TZipFile.ZipDirectoryContents(TargetFile, FWorkingDirectory);
    FArchiveFile := TargetFile;
    UpdateCaption;
  except
    on E: Exception do
      MessageDlg('Could not save the ZIP file:' + sLineBreak +
        E.Message, mtError, [mbOK], 0);
  end;
end;

end.
