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
  System.Math,
  System.Generics.Collections, System.JSON, System.IOUtils, System.UITypes,
  System.Zip,
  JsonEditorModel,
  Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.Menus, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Imaging.pngimage, Vcl.Grids;

type
  TJsonEditorTab = class
  public
    TabSheet: TTabSheet;
    TreeView: TTreeView;
    EditorRoot: TJsonEditorNode;
    JsonDocument: TJSONValue;
    FileName: string;
    destructor Destroy; override;
  end;

  TForm1 = class(TForm)
    MainMenu1: TMainMenu;
    mnuFile: TMenuItem;
    mnuOpen: TMenuItem;
    mnuSave: TMenuItem;
    Image1: TImage;
    Button1: TButton;
    pgCSV: TPageControl;
    PageControl1: TPageControl;
    tsJSON: TTabSheet;
    tsImages: TTabSheet;
    tsStrings: TTabSheet;
    tsFonts: TTabSheet;
    pgJSON: TPageControl;
    Panel1: TPanel;
    ListBox1: TListBox;
    Panel2: TPanel;
    Label1: TLabel;
    pnlPreview: TPanel;
    imgPreview: TImage;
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
    procedure JsonPageControlChange(Sender: TObject);
    procedure TreeViewCustomDrawItem(Sender: TCustomTreeView; Node: TTreeNode; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure PopupMenuPopup(Sender: TObject);
    procedure ListBox1Click(Sender: TObject);
    procedure Panel1Resize(Sender: TObject);
    procedure UpdateImageBackground;
    procedure ImageBackgroundPaint(Sender: TObject);
    procedure LoadNewClick(Sender: TObject);
    procedure FontListBoxClick(Sender: TObject);
    procedure FontPanelResize(Sender: TObject);
    procedure FontPreviewPaint(Sender: TObject);
    procedure LoadFontClick(Sender: TObject);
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
    FWorkingDirectory: string;
    FArchiveFile: string;
    FTotalTreeNodes: Int64;
    FBuiltTreeNodes: Int64;
    FCSVGrids: TObjectList<TStringGrid>;
    FCSVFileNames: TStringList;
    FJsonTabs: TObjectList<TJsonEditorTab>;
    FActiveJsonTab: TJsonEditorTab;
    FFontPanel: TPanel;
    FFontListBox: TListBox;
    FFontPreview: TPaintBox;
    FFontFooter: TPanel;
    FFontStatus: TLabel;
    FFontLoadButton: TButton;
    FImageBackground: TPaintBox;
    FCartPreview: TPaintBox;
    FCurrentFontFile: string;
    FCurrentFontFace: string;
    FWelcomeLabel: TLabel;
    procedure ActivateTreeView(ATreeView: TTreeView);
    procedure ActivateJsonTab(ATab: TJsonEditorTab);
    procedure StoreActiveEditor;
    procedure ClearEditor(AFreeDataInBackground: Boolean = False);
    procedure ClearJsonTabs;
    procedure UpdateCaption;
    procedure LoadWorkspace(const ADirectory: string);
    procedure LoadCSVFiles(const ADirectory: string);
    procedure SaveCSVFiles;
    procedure SaveWorkspaceFiles;
    procedure PopulateImageList(const ADirectory: string);
    procedure PopulateFontList(const ADirectory: string);
    procedure ReleaseFontPreview;
    procedure CreateFontTabControls;
    function CountTreeNodes(ANode: TJsonEditorNode): Int64;
    procedure BuildTreeNode(ANode: TJsonEditorNode; AParent: TTreeNode);
    function FindNode(ANode: TJsonEditorNode; const AText: string; ASearchKeys: Boolean): TJsonEditorNode;
    procedure UpdateFindMenuItem;
    function SelectedNode: TJsonEditorNode;
    procedure LoadJson(const AFileName: string);
    procedure RefreshEditor(var ADocument: TJSONValue);
    procedure UpdateCartPreview;
    procedure CartPreviewPaint(Sender: TObject);
  end;

var
  Form1: TForm1;

const
  CURLY_BRACE = 'Object'; //denotes an object
  SQUARE_BRACKET = 'Array'; //denotes an array
  STRING_TEXT = '""'; //denotes a string
  MAX_INITIAL_ROOT_CHILDREN = 500; //if there is LESS than this number, auto open the first node

implementation

{$R *.dfm}

type
  TResponsiveStringGrid = class(TStringGrid)
  protected
    procedure Resize; override;
  public
    procedure ResizeColumns;
  end;

function JsonValueAtPath(AValue: TJSONValue;
  const APath: array of string): TJSONValue;
var
  Segment: string;
  ItemIndex: Integer;
begin
  Result := AValue;
  for Segment in APath do
  begin
    if Result is TJSONObject then
      Result := TJSONObject(Result).GetValue(Segment)
    else if (Result is TJSONArray) and TryStrToInt(Segment, ItemIndex) and
      (ItemIndex >= 0) and (ItemIndex < TJSONArray(Result).Count) then
      Result := TJSONArray(Result).Items[ItemIndex]
    else
      Exit(nil);

    if Result = nil then
      Exit;
  end;
end;

function JsonColorAtPath(AValue: TJSONValue;
  const APath: array of string; out AColor: TColor): Boolean;
var
  ColorValue: TJSONValue;
  ColorText: string;
  Red, Green, Blue: Integer;
begin
  Result := False;
  ColorValue := JsonValueAtPath(AValue, APath);
  if not (ColorValue is TJSONString) then
    Exit;

  ColorText := TJSONString(ColorValue).Value;
  if (Length(ColorText) <> 7) or (ColorText[1] <> '#') or
    not TryStrToInt('$' + Copy(ColorText, 2, 2), Red) or
    not TryStrToInt('$' + Copy(ColorText, 4, 2), Green) or
    not TryStrToInt('$' + Copy(ColorText, 6, 2), Blue) then
    Exit;

  AColor := RGB(Red, Green, Blue);
  Result := True;
end;

/// <summary>
/// Reads the font family name from a TrueType or OpenType font file.
/// </summary>
/// <param name="AFileName">The path to the font file.</param>
/// <returns>The font family name.</returns>
function FontFamilyNameFromFile(const AFileName: string): string;

  function ReadBigEndianCardinal(AStream: TStream): Cardinal;
  var
    Bytes: array[0..3] of Byte;
  begin
    AStream.ReadBuffer(Bytes, SizeOf(Bytes));
    Result := (Cardinal(Bytes[0]) shl 24) or (Cardinal(Bytes[1]) shl 16) or (Cardinal(Bytes[2]) shl 8) or Bytes[3];
  end;

  function ReadBigEndianWord(AStream: TStream): Word;
  var
    Bytes: array[0..1] of Byte;
  begin
    AStream.ReadBuffer(Bytes, SizeOf(Bytes));
    Result := (Word(Bytes[0]) shl 8) or Bytes[1];
  end;

var
  FontStream: TFileStream;
  TableCount: Word;
  TableIndex: Integer;
  TableTag: array[0..3] of AnsiChar;
  TableName: AnsiString;
  TableOffset: Cardinal;
  TableLength: Cardinal;
  NameTableOffset: Cardinal;
  NameTableLength: Cardinal;
  RecordCount: Word;
  StringOffset: Word;
  RecordIndex: Integer;
  PlatformId: Word;
  LanguageId: Word;
  NameId: Word;
  NameLength: Word;
  NameOffset: Word;
  CandidateScore: Integer;
  BestScore: Integer;
  NameBytes: TBytes;
  NameValue: string;
begin
  Result := '';
  FontStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try
    FontStream.Position := 4;
    TableCount := ReadBigEndianWord(FontStream);
    FontStream.Position := 12;
    NameTableOffset := 0;
    NameTableLength := 0;
    for TableIndex := 0 to TableCount - 1 do
    begin
      FontStream.ReadBuffer(TableTag, SizeOf(TableTag));
      ReadBigEndianCardinal(FontStream);
      TableOffset := ReadBigEndianCardinal(FontStream);
      TableLength := ReadBigEndianCardinal(FontStream);
      SetString(TableName, PAnsiChar(@TableTag[0]), SizeOf(TableTag));
      if TableName = 'name' then
      begin
        NameTableOffset := TableOffset;
        NameTableLength := TableLength;
        Break;
      end;
    end;

    if (NameTableLength < 6) or (UInt64(NameTableOffset) + NameTableLength > UInt64(FontStream.Size)) then
      raise Exception.Create('The font does not contain a valid name table.');

    FontStream.Position := NameTableOffset + 2;
    RecordCount := ReadBigEndianWord(FontStream);
    StringOffset := ReadBigEndianWord(FontStream);
    if UInt64(6) + UInt64(RecordCount) * 12 > NameTableLength then
      raise Exception.Create('The font contains an invalid name table.');

    BestScore := -1;
    for RecordIndex := 0 to RecordCount - 1 do
    begin
      FontStream.Position := Int64(NameTableOffset) + 6 + Int64(RecordIndex) * 12;
      PlatformId := ReadBigEndianWord(FontStream);
      ReadBigEndianWord(FontStream);
      LanguageId := ReadBigEndianWord(FontStream);
      NameId := ReadBigEndianWord(FontStream);
      NameLength := ReadBigEndianWord(FontStream);
      NameOffset := ReadBigEndianWord(FontStream);

      if (NameId <> 1) or (NameLength = 0) or (UInt64(StringOffset) + NameOffset + NameLength > NameTableLength) then
        Continue;

      if (PlatformId = 0) or (PlatformId = 3) then
      begin
        CandidateScore := 2;
        if LanguageId = $0409 then
          Inc(CandidateScore, 2);
      end
      else if PlatformId = 1 then
        CandidateScore := 1
      else
        Continue;

      if CandidateScore <= BestScore then
        Continue;

      SetLength(NameBytes, NameLength);
      FontStream.Position := NameTableOffset + StringOffset + NameOffset;
      FontStream.ReadBuffer(NameBytes[0], NameLength);

      if (PlatformId = 0) or (PlatformId = 3) then
        NameValue := TEncoding.BigEndianUnicode.GetString(NameBytes)
      else
        NameValue := TEncoding.ANSI.GetString(NameBytes);
      NameValue := Trim(NameValue);

      if NameValue <> '' then
      begin
        Result := NameValue;
        BestScore := CandidateScore;
      end;
    end;

    if Result = '' then
      raise Exception.Create('The font does not contain a family name.');
  finally
    FontStream.Free;
  end;
end;

procedure TResponsiveStringGrid.Resize;
begin
  inherited;
  ResizeColumns;
end;

/// <summary>
/// Resizes the columns of the string grid to fill the available width evenly.
/// </summary>
procedure TResponsiveStringGrid.ResizeColumns;
var
  Column: Integer;
  ColumnWidth: Integer;
  ExtraPixels: Integer;
begin
  if ColCount = 0 then
    Exit;

  ColumnWidth := ClientWidth div ColCount;
  ExtraPixels := ClientWidth mod ColCount;
  for Column := 0 to ColCount - 1 do
    ColWidths[Column] := ColumnWidth + Ord(Column < ExtraPixels);
end;

/// <summary>
/// Encodes a string for use in a CSV file.
/// </summary>
/// <param name="AValue">The string to encode.</param>
/// <returns>The encoded string.</returns>
function EncodeCSVField(const AValue: string): string;
begin
  if (Pos(';', AValue) > 0) or (Pos('"', AValue) > 0) or
    (Pos(#13, AValue) > 0) or (Pos(#10, AValue) > 0) or
    (AValue <> Trim(AValue)) 
  then
    Result := '"' + StringReplace(AValue, '"', '""', [rfReplaceAll]) + '"'
  else
    Result := AValue;
end;

destructor TJsonEditorTab.Destroy;
begin
  EditorRoot.Free;
  JsonDocument.Free;
  inherited;
end;

/// <summary>
/// Initializes the form and sets up the user interface.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
procedure TForm1.FormCreate(Sender: TObject);
var
  MenuItem: TMenuItem;
  EditMenu: TMenuItem;
begin
  Caption := 'Shopreme configurator';
  Position := poScreenCenter;
  FCSVGrids := TObjectList<TStringGrid>.Create(False);
  FCSVFileNames := TStringList.Create;
  FJsonTabs := TObjectList<TJsonEditorTab>.Create(True);
  FTreeView := nil;
  FActiveJsonTab := nil;
  pgJSON.OnChange := JsonPageControlChange;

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

  ListBox1.Items.Clear;
  ListBox1.Sorted := True;
  ListBox1.OnClick := ListBox1Click;
  Button1.OnClick := LoadNewClick;
  CreateFontTabControls;
  Image1.Picture.Graphic := nil;
  Label1.Caption := '';
  imgPreview.Align := alClient;
  imgPreview.SendToBack;
  FCartPreview := TPaintBox.Create(Self);
  FCartPreview.Parent := pnlPreview;
  FCartPreview.Align := alClient;
  FCartPreview.OnPaint := CartPreviewPaint;
  FCartPreview.BringToFront;
  FImageBackground := TPaintBox.Create(Self);
  FImageBackground.Parent := Panel1;
  FImageBackground.OnPaint := ImageBackgroundPaint;
  FImageBackground.SendToBack;
  Panel1Resize(Panel1);

  FWorkingDirectory := TPath.Combine(TPath.GetTempPath, 'Shopreme-configurator-' + TPath.GetRandomFileName);
  TDirectory.CreateDirectory(FWorkingDirectory);

  pgJSON.Visible := False;
  FWelcomeLabel := TLabel.Create(Self);
  FWelcomeLabel.Parent := tsJSON;
  FWelcomeLabel.Align := alClient;
  FWelcomeLabel.Alignment := taCenter;
  FWelcomeLabel.Layout := tlCenter;
  FWelcomeLabel.AutoSize := False;
  FWelcomeLabel.WordWrap := True;
  FWelcomeLabel.Font.Size := 12;
  FWelcomeLabel.Caption :=
    'Please open a Shopreme zip file. The zip file can be obtained from:' +
    sLineBreak +
    'Shopreme Management Console > Portable scanners > Manage styling';
  FWelcomeLabel.BringToFront;

  PageControl1.ActivePage := tsJSON;
end;

/// <summary>
/// Cleans up resources when the form is destroyed.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
procedure TForm1.FormDestroy(Sender: TObject);
begin
  ReleaseFontPreview;
  ClearJsonTabs;
  FJsonTabs.Free;
  FCSVGrids.Free;
  FCSVFileNames.Free;

  if FWorkingDirectory <> '' then
    try
      TDirectory.Delete(FWorkingDirectory, True);
    except
      on E: Exception do
        MessageDlg('Could not remove the temporary workspace:' + sLineBreak + E.Message, mtWarning, [mbOK], 0);
    end;
end;

/// <summary>
/// Clears the editor and optionally frees the data in the background.
/// </summary>
/// <param name="AFreeDataInBackground">Indicates whether to free the data in the background.</param>
procedure TForm1.ClearEditor(AFreeDataInBackground: Boolean);
var
  OldEditorRoot: TJsonEditorNode;
  OldJsonDocument: TJSONValue;
  CleanupThread: TThread;
begin
  StoreActiveEditor;
  if FTreeView <> nil then
  begin
    FTreeView.Items.BeginUpdate;
    try
      FTreeView.Items.Clear;
    finally
      FTreeView.Items.EndUpdate;
    end;
  end;

  OldEditorRoot := FEditorRoot;
  FEditorRoot := nil;
  OldJsonDocument := FJsonDocument;
  FJsonDocument := nil;
  FCurrentFile := '';
  UpdateCaption;
  StoreActiveEditor;
  UpdateFindMenuItem;

  if AFreeDataInBackground and ((OldEditorRoot <> nil) or (OldJsonDocument <> nil)) then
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

/// <summary>
/// Stores the active editor state.
/// </summary>
procedure TForm1.StoreActiveEditor;
begin
  if FActiveJsonTab <> nil then
  begin
    FActiveJsonTab.EditorRoot := FEditorRoot;
    FActiveJsonTab.JsonDocument := FJsonDocument;
    FActiveJsonTab.FileName := FCurrentFile;
  end;
end;

/// <summary>
/// Activates the tree view.
/// </summary>
/// <param name="ATreeView">The tree view to activate.</param>
procedure TForm1.ActivateTreeView(ATreeView: TTreeView);
var
  JsonTab: TJsonEditorTab;
begin
  if ATreeView = nil then
    Exit;

  for JsonTab in FJsonTabs do
    if JsonTab.TreeView = ATreeView then
    begin
      ActivateJsonTab(JsonTab);
      Exit;
    end;
end;

/// <summary>
/// Activates the specified JSON editor tab.
/// </summary>
/// <param name="ATab">The JSON editor tab to activate.</param>
procedure TForm1.ActivateJsonTab(ATab: TJsonEditorTab);
begin
  if (ATab = nil) or (ATab = FActiveJsonTab) then
    Exit;

  StoreActiveEditor;
  FActiveJsonTab := ATab;
  FTreeView := ATab.TreeView;
  FEditorRoot := ATab.EditorRoot;
  FJsonDocument := ATab.JsonDocument;
  FCurrentFile := ATab.FileName;
  ATab.EditorRoot := nil;
  ATab.JsonDocument := nil;
  ATab.FileName := '';

  UpdateFindMenuItem;
  UpdateCaption;
  UpdateCartPreview;
end;

/// <summary>
/// Clears the JSON tabs.
/// </summary>
procedure TForm1.ClearJsonTabs;
begin
  StoreActiveEditor;
  pgJSON.OnChange := nil;
  while pgJSON.PageCount > 0 do
    pgJSON.Pages[0].Free;
  FActiveJsonTab := nil;
  FTreeView := nil;
  FEditorRoot := nil;
  FJsonDocument := nil;
  FCurrentFile := '';
  FJsonTabs.Clear;
  UpdateFindMenuItem;
  UpdateCartPreview;
end;

/// <summary>
/// Updates the find menu item based on the presence of JSON data.
/// </summary>
procedure TForm1.UpdateFindMenuItem;
var
  JsonTab: TJsonEditorTab;
  HasJson: Boolean;
begin
  HasJson := FEditorRoot <> nil;
  for JsonTab in FJsonTabs do
    HasJson := HasJson or (JsonTab.EditorRoot <> nil);

  if FFindMenuItem <> nil then
    FFindMenuItem.Enabled := HasJson or ((FCSVGrids <> nil) and (FCSVGrids.Count > 0));
end;

/// <summary>
/// Handles the change event of the JSON page control.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
procedure TForm1.JsonPageControlChange(Sender: TObject);
var
  JsonTab: TJsonEditorTab;
begin
  if pgJSON.ActivePage = nil then
    Exit;

  for JsonTab in FJsonTabs do
  begin
    if JsonTab.TabSheet = pgJSON.ActivePage then
    begin
      ActivateJsonTab(JsonTab);
      Exit;
    end;
  end;
end;

/// <summary>
/// Updates the form caption based on the current archive file.
/// </summary>
procedure TForm1.UpdateCaption;
begin
  if FArchiveFile <> '' then
    Caption := 'Shopreme configurator - ' + ExtractFileName(FArchiveFile)
  else
    Caption := 'Shopreme configurator';
end;

/// <summary>
/// Populates the image list with images from the specified directory.
/// </summary>
/// <param name="ADirectory">The directory containing the images.</param>
procedure TForm1.PopulateImageList(const ADirectory: string);
var
  FileName: string;
  RelativeName: string;
begin
  ListBox1.Items.BeginUpdate;
  try
    ListBox1.Clear;
    for FileName in TDirectory.GetFiles(ADirectory, '*.png', TSearchOption.soAllDirectories) do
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

/// <summary>
/// Creates the font tab controls.
/// </summary>
procedure TForm1.CreateFontTabControls;
begin
  FFontFooter := TPanel.Create(Self);
  FFontFooter.Parent := tsFonts;
  FFontFooter.Align := alBottom;
  FFontFooter.Height := 41;
  FFontFooter.TabOrder := 1;

  FFontStatus := TLabel.Create(Self);
  FFontStatus.Parent := FFontFooter;
  FFontStatus.Align := alClient;
  FFontStatus.Layout := tlCenter;
  FFontStatus.Caption := '';

  FFontLoadButton := TButton.Create(Self);
  FFontLoadButton.Parent := FFontFooter;
  FFontLoadButton.Align := alRight;
  FFontLoadButton.Width := 100;
  FFontLoadButton.Caption := 'Load font...';
  FFontLoadButton.OnClick := LoadFontClick;

  FFontPanel := TPanel.Create(Self);
  FFontPanel.Parent := tsFonts;
  FFontPanel.Align := alClient;
  FFontPanel.OnResize := FontPanelResize;
  FFontPanel.TabOrder := 0;

  FFontListBox := TListBox.Create(Self);
  FFontListBox.Parent := FFontPanel;
  FFontListBox.Align := alLeft;
  FFontListBox.ItemHeight := 15;
  FFontListBox.OnClick := FontListBoxClick;
  FFontListBox.TabOrder := 0;

  FFontPreview := TPaintBox.Create(Self);
  FFontPreview.Parent := FFontPanel;
  FFontPreview.Align := alClient;
  FFontPreview.OnPaint := FontPreviewPaint;
  FFontPreview.Visible := True;
  FontPanelResize(FFontPanel);
end;

/// <summary>
/// Releases the font preview and removes the font resource if loaded.
/// </summary>
procedure TForm1.ReleaseFontPreview;
begin
  if FCurrentFontFile <> '' then
  begin
    RemoveFontResourceEx(PChar(FCurrentFontFile), FR_PRIVATE, nil);
    FCurrentFontFile := '';
    FCurrentFontFace := '';
  end;

  if FFontStatus <> nil then
    FFontStatus.Caption := '';
  if FFontPreview <> nil then
    FFontPreview.Invalidate;
end;

/// <summary>
/// Populates the font list with fonts from the specified directory.
/// </summary>
/// <param name="ADirectory">The directory containing the font files.</param>
procedure TForm1.PopulateFontList(const ADirectory: string);
var
  FileName: string;
  Extension: string;
  RelativeName: string;
begin
  ReleaseFontPreview;
  FFontListBox.Items.BeginUpdate;
  try
    FFontListBox.Clear;
    for FileName in TDirectory.GetFiles(ADirectory, '*', TSearchOption.soAllDirectories) do
    begin
      Extension := ExtractFileExt(FileName);
      if not (SameText(Extension, '.ttf') or SameText(Extension, '.otf')) then
        Continue;

      RelativeName := ExtractRelativePath(
        IncludeTrailingPathDelimiter(ExpandFileName(ADirectory)),
        ExpandFileName(FileName));
      FFontListBox.Items.Add(RelativeName);
    end;
  finally
    FFontListBox.Items.EndUpdate;
  end;

  if FFontListBox.Items.Count > 0 then
  begin
    FFontListBox.ItemIndex := 0;
    FontListBoxClick(FFontListBox);
  end
  else
    FFontPreview.Invalidate;
end;

/// <summary>
/// Handles the click event of the font list box.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
procedure TForm1.FontListBoxClick(Sender: TObject);
var
  FontFile: string;
begin
  ReleaseFontPreview;
  if (FFontListBox.ItemIndex < 0) or (FWorkingDirectory = '') then
    Exit;

  FontFile := TPath.Combine(FWorkingDirectory,
    FFontListBox.Items[FFontListBox.ItemIndex]);
  try
    FCurrentFontFace := FontFamilyNameFromFile(FontFile);
    if AddFontResourceEx(PChar(FontFile), FR_PRIVATE, nil) = 0 then
      raise Exception.Create('Windows could not load this font.');
    FCurrentFontFile := FontFile;
    FFontStatus.Caption := 'Family: ' + FCurrentFontFace;
    FFontPreview.Invalidate;
  except
    on E: Exception do
    begin
      FCurrentFontFace := '';
      FFontStatus.Caption := '';
      FFontPreview.Invalidate;
      MessageDlg('Could not preview the selected font:' + sLineBreak + E.Message, mtError, [mbOK], 0);
    end;
  end;
end;

/// <summary>
/// Handles the paint event of the font preview.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
procedure TForm1.FontPreviewPaint(Sender: TObject);
begin
  FFontPreview.Canvas.Brush.Color := clWindow;
  FFontPreview.Canvas.FillRect(FFontPreview.ClientRect);
  if FCurrentFontFile = '' then
    Exit;

  FFontPreview.Canvas.Font.Name := FCurrentFontFace;
  FFontPreview.Canvas.Font.Color := clWindowText;
  FFontPreview.Canvas.Font.Size := 24;
  FFontPreview.Canvas.TextOut(16, 20, 'The quick brown fox jumps over the lazy dog');
  FFontPreview.Canvas.TextOut(16, 75, 'ABCDEFGHIJKLMNOPQRSTUVWXYZ');
  FFontPreview.Canvas.TextOut(16, 130, 'abcdefghijklmnopqrstuvwxyz');
  FFontPreview.Canvas.TextOut(16, 185, '1234567890 `~!@#$%^&*()_+-=[]{}|;:,."*<>/?');
end;

/// <summary>
/// Handles the resize event of the font panel.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
procedure TForm1.FontPanelResize(Sender: TObject);
begin
  if (FFontPanel <> nil) and (FFontListBox <> nil) then
    FFontListBox.Width := (FFontPanel.ClientWidth * 3) div 10;
end;

/// <summary>
/// Handles the click event of the load font button.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
procedure TForm1.LoadFontClick(Sender: TObject);
var
  Dialog: TOpenDialog;
  DestinationFile: string;
  RelativeName: string;
  ItemIndex: Integer;
  SameFile: Boolean;
begin
  if FWorkingDirectory = '' then
  begin
    MessageDlg('Open a workspace before loading a font.', mtInformation, [mbOK], 0);
    Exit;
  end;

  Dialog := TOpenDialog.Create(Self);
  try
    try
      Dialog.Filter := 'Font files (*.ttf;*.otf)|*.ttf;*.otf';
      Dialog.DefaultExt := 'otf';
      Dialog.Options := Dialog.Options + [ofFileMustExist];
      if not Dialog.Execute then
        Exit;

      DestinationFile := TPath.Combine(FWorkingDirectory, ExtractFileName(Dialog.FileName));
      SameFile := SameText(ExpandFileName(Dialog.FileName), ExpandFileName(DestinationFile));
      if TFile.Exists(DestinationFile) and not SameFile and
        (MessageDlg('A font with this file name already exists. Replace it?',
          mtConfirmation, [mbYes, mbNo], 0) <> mrYes) then
        Exit;

      if not SameFile then
      begin
        if SameText(FCurrentFontFile, DestinationFile) then
          ReleaseFontPreview;
        TFile.Copy(Dialog.FileName, DestinationFile, True);
      end;

      RelativeName := ExtractFileName(DestinationFile);
      PopulateFontList(FWorkingDirectory);
      ItemIndex := FFontListBox.Items.IndexOf(RelativeName);
      if ItemIndex >= 0 then
      begin
        FFontListBox.ItemIndex := ItemIndex;
        FontListBoxClick(FFontListBox);
      end;
    except
      on E: Exception do
        MessageDlg('Could not load the font:' + sLineBreak + E.Message, mtError, [mbOK], 0);
    end;
  finally
    Dialog.Free;
  end;
end;

/// <summary>
/// Handles the click event of the image list box.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
procedure TForm1.ListBox1Click(Sender: TObject);
var
  ImageFile: string;
begin
  if (ListBox1.ItemIndex < 0) or (FWorkingDirectory = '') then
    Exit;

  ImageFile := TPath.Combine(FWorkingDirectory, ListBox1.Items[ListBox1.ItemIndex]);
  Image1.Picture.Graphic := nil;
  UpdateImageBackground;
  Label1.Caption := '';
  try
    Image1.Picture.LoadFromFile(ImageFile);
    if Image1.Picture.Graphic <> nil then
    begin
      Label1.Caption := Format('Width: %dpx Height: %dpx', [Image1.Picture.Width, Image1.Picture.Height]);
      UpdateImageBackground;
    end;
  except
    on E: Exception do
      MessageDlg('Could not load the selected PNG:' + sLineBreak + E.Message, mtError, [mbOK], 0);
  end;
end;

/// <summary>
/// Handles the resize event of the panel.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
procedure TForm1.Panel1Resize(Sender: TObject);
begin
  ListBox1.Width := (Panel1.ClientWidth * 3) div 10;
  if FImageBackground <> nil then
  begin
    Panel1.Realign;
    UpdateImageBackground;
  end;
end;

procedure TForm1.UpdateImageBackground;
var
  ImageWidth, ImageHeight: Integer;
  ClientWidth, ClientHeight: Integer;
  AspectRatio: Double;
  ImageRect: TRect;
begin
  if (FImageBackground = nil) or (Image1.Picture.Graphic = nil) then
  begin
    if FImageBackground <> nil then
      FImageBackground.Visible := False;
    Exit;
  end;

  ImageWidth := Image1.Picture.Width;
  ImageHeight := Image1.Picture.Height;
  ClientWidth := Image1.ClientWidth;
  ClientHeight := Image1.ClientHeight;
  if (ImageWidth <= 0) or (ImageHeight <= 0) or (ClientWidth <= 0) or (ClientHeight <= 0) then
  begin
    FImageBackground.Visible := False;
    Exit;
  end;

  if Image1.Stretch or (Image1.Proportional and ((ImageWidth > ClientWidth) or (ImageHeight > ClientHeight))) then
  begin
    if Image1.Proportional then
    begin
      AspectRatio := ImageWidth / ImageHeight;
      if ImageWidth > ImageHeight then
      begin
        ImageWidth := ClientWidth;
        ImageHeight := Trunc(ClientWidth / AspectRatio);
        if ImageHeight > ClientHeight then
        begin
          ImageHeight := ClientHeight;
          ImageWidth := Trunc(ClientHeight * AspectRatio);
        end;
      end
      else
      begin
        ImageHeight := ClientHeight;
        ImageWidth := Trunc(ClientHeight * AspectRatio);
        if ImageWidth > ClientWidth then
        begin
          ImageWidth := ClientWidth;
          ImageHeight := Trunc(ClientWidth / AspectRatio);
        end;
      end;
    end
    else
    begin
      ImageWidth := ClientWidth;
      ImageHeight := ClientHeight;
    end;
  end;

  ImageRect := Rect(0, 0, ImageWidth, ImageHeight);
  if Image1.Center then
    OffsetRect(ImageRect, (ClientWidth - ImageWidth) div 2, (ClientHeight - ImageHeight) div 2);
  OffsetRect(ImageRect, Image1.Left, Image1.Top);

  FImageBackground.BoundsRect := ImageRect;
  FImageBackground.Visible := True;
  FImageBackground.Invalidate;
end;

/// <summary>
/// Paints a checkerboard behind the transparent image preview.
/// </summary>
procedure TForm1.ImageBackgroundPaint(Sender: TObject);
const
  CellSize = 16;
var
  X, Y: Integer;
  CellRect, PaintRect: TRect;
begin
  PaintRect := TPaintBox(Sender).ClientRect;
  TPaintBox(Sender).Canvas.Brush.Style := bsSolid;
  TPaintBox(Sender).Canvas.Brush.Color := clWhite;
  TPaintBox(Sender).Canvas.FillRect(PaintRect);
  TPaintBox(Sender).Canvas.Brush.Color := RGB(224, 224, 224);

  Y := PaintRect.Top;
  while Y < PaintRect.Bottom do
  begin
    X := PaintRect.Left;
    while X < PaintRect.Right do
    begin
      if (((X - PaintRect.Left) div CellSize) + ((Y - PaintRect.Top) div CellSize)) mod 2 = 0 then
      begin
        CellRect := Rect(X, Y, X + CellSize, Y + CellSize);
        if CellRect.Right > PaintRect.Right then
          CellRect.Right := PaintRect.Right;
        if CellRect.Bottom > PaintRect.Bottom then
          CellRect.Bottom := PaintRect.Bottom;
        TPaintBox(Sender).Canvas.FillRect(CellRect);
      end;
      Inc(X, CellSize);
    end;
    Inc(Y, CellSize);
  end;
end;

/// <summary>
/// Handles the click event of the load new button.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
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
    MessageDlg('Open a workspace before loading an image.', mtInformation, [mbOK], 0);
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

      DestinationFile := TPath.Combine(FWorkingDirectory, ListBox1.Items[ListBox1.ItemIndex]);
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
        MessageDlg('Could not replace the selected PNG:' + sLineBreak + E.Message, mtError, [mbOK], 0);
    end;
  finally
    Dialog.Free;
  end;
end;

/// <summary>
/// Loads the workspace from the specified directory.
/// </summary>
/// <param name="ADirectory">The directory containing the workspace files.</param>
procedure TForm1.LoadWorkspace(const ADirectory: string);
var
  JSONFiles: TStringList;
  FileName: string;
  RelativeName: string;
  Parsed: TJSONValue;
  JsonTab: TJsonEditorTab;
  TreeView: TTreeView;
begin
  JSONFiles := TStringList.Create;
  try
    JSONFiles.Sorted := True;
    for FileName in TDirectory.GetFiles(ADirectory, '*', TSearchOption.soAllDirectories) do
      if SameText(ExtractFileExt(FileName), '.json') then
        JSONFiles.Add(FileName);

    for FileName in JSONFiles do
    begin
      Parsed := TJSONObject.ParseJSONValue(TFile.ReadAllText(FileName, TEncoding.UTF8));
      if Parsed = nil then
        raise Exception.CreateFmt('The JSON file "%s" is invalid.', [ExtractFileName(FileName)]);
      Parsed.Free;
    end;

    ClearJsonTabs;
    pgJSON.OnChange := nil;
    try
      for FileName in JSONFiles do
      begin
        JsonTab := TJsonEditorTab.Create;
        FJsonTabs.Add(JsonTab);
        JsonTab.TabSheet := TTabSheet.Create(pgJSON);
        JsonTab.TabSheet.PageControl := pgJSON;
        RelativeName := ExtractRelativePath(
          IncludeTrailingPathDelimiter(ExpandFileName(ADirectory)),
          ExpandFileName(FileName));
        JsonTab.TabSheet.Caption := ChangeFileExt(RelativeName, '');

        TreeView := TTreeView.Create(JsonTab.TabSheet);
        JsonTab.TreeView := TreeView;
        TreeView.Parent := JsonTab.TabSheet;
        TreeView.Align := alClient;
        TreeView.ReadOnly := True;
        TreeView.HideSelection := False;
        TreeView.ShowButtons := True;
        TreeView.ShowLines := True;
        TreeView.ShowRoot := True;
        TreeView.OnEnter := TreeViewEnter;
        TreeView.OnMouseDown := TreeViewMouseDown;
        TreeView.OnCustomDrawItem := TreeViewCustomDrawItem;
        TreeView.OnDblClick := EditValueClick;
        TreeView.PopupMenu := FPopupMenu;

        pgJSON.ActivePage := JsonTab.TabSheet;
        ActivateJsonTab(JsonTab);
        LoadJson(FileName);
      end;
    finally
      pgJSON.OnChange := JsonPageControlChange;
    end;

    if FJsonTabs.Count > 0 then
    begin
      pgJSON.ActivePage := FJsonTabs[0].TabSheet;
      ActivateJsonTab(FJsonTabs[0]);
    end;

    PageControl1.ActivePage := tsJSON;
    LoadCSVFiles(ADirectory);
  finally
    JSONFiles.Free;
  end;
end;

/// <summary>
/// Loads the CSV files from the specified directory.
/// </summary>
/// <param name="ADirectory">The directory containing the CSV files.</param>
procedure TForm1.LoadCSVFiles(const ADirectory: string);
var
  FileName: string;
  RelativeName: string;
  CSVFiles: TArray<string>;
  Lines: TStringList;
  Fields: TStringList;
  TabSheet: TTabSheet;
  Grid: TResponsiveStringGrid;
  I: Integer;
  Row: Integer;
  Column: Integer;
begin
  FCSVGrids.Clear;
  FCSVFileNames.Clear;
  while pgCSV.PageCount > 0 do
    pgCSV.Pages[0].Free;

  CSVFiles := TDirectory.GetFiles(ADirectory, '*', TSearchOption.soAllDirectories);
  for FileName in CSVFiles do
    if SameText(ExtractFileExt(FileName), '.csv') then
    begin
      TabSheet := nil;
      Lines := TStringList.Create;
      Fields := TStringList.Create;
      try
        try
          Lines.LoadFromFile(FileName, TEncoding.UTF8);
          if Lines.Count = 0 then
            raise Exception.CreateFmt('The CSV file "%s" is empty.', [ExtractFileName(FileName)]);

          Fields.StrictDelimiter := True;
          Fields.Delimiter := ';';
          Fields.QuoteChar := '"';
          Fields.DelimitedText := Lines[0];

          TabSheet := TTabSheet.Create(pgCSV);
          TabSheet.PageControl := pgCSV;
          RelativeName := ExtractRelativePath(
            IncludeTrailingPathDelimiter(ExpandFileName(ADirectory)),
            ExpandFileName(FileName));
          TabSheet.Caption := ChangeFileExt(RelativeName, '');

          Grid := TResponsiveStringGrid.Create(TabSheet);
          Grid.Parent := TabSheet;
          Grid.Align := alClient;
          Grid.ColCount := Fields.Count;
          Grid.RowCount := 2;
          Grid.FixedCols := 1;
          Grid.FixedRows := 1;
          Grid.ResizeColumns;
          Grid.Options := Grid.Options + [goEditing];
          for Column := 0 to Grid.ColCount - 1 do
            Grid.Cells[Column, 0] := Fields[Column];

          Row := 1;
          for I := 1 to Lines.Count - 1 do
          begin
            if Trim(Lines[I]) = '' then
              Continue;
            Fields.DelimitedText := Lines[I];
            if Fields.Count <> Grid.ColCount then
              raise Exception.CreateFmt('The CSV file "%s" has an invalid number of columns on line %d.', [ExtractFileName(FileName), I + 1]);
            Grid.RowCount := Row + 1;
            for Column := 0 to Grid.ColCount - 1 do
              Grid.Cells[Column, Row] := Fields[Column];
            Inc(Row);
          end;

          FCSVFileNames.Add(FileName);
          FCSVGrids.Add(Grid);
        except
          if TabSheet <> nil then
            TabSheet.Free;
          raise;
        end;
      finally
        Fields.Free;
        Lines.Free;
      end;
    end;

  UpdateFindMenuItem;
end;

/// <summary>
/// Saves the loaded CSV files to their respective directories.
/// </summary>
procedure TForm1.SaveCSVFiles;
var
  Lines: TStringList;
  Grid: TStringGrid;
  I: Integer;
  Row: Integer;
  Column: Integer;
  LastRow: Integer;
  RowText: string;
  IsEmptyRow: Boolean;
begin
  if FCSVGrids.Count <> FCSVFileNames.Count then
    raise Exception.Create('The loaded CSV file list is inconsistent.');

  Lines := TStringList.Create;
  try
    for I := 0 to FCSVGrids.Count - 1 do
    begin
      Grid := FCSVGrids[I];
      LastRow := Grid.RowCount - 1;
      while LastRow > 0 do
      begin
        IsEmptyRow := True;
        for Column := 0 to Grid.ColCount - 1 do
          if Grid.Cells[Column, LastRow] <> '' then
          begin
            IsEmptyRow := False;
            Break;
          end;

        if not IsEmptyRow then
          Break;
        Dec(LastRow);
      end;

      Lines.Clear;
      for Row := 0 to LastRow do
      begin
        RowText := '';
        for Column := 0 to Grid.ColCount - 1 do
        begin
          if Column > 0 then
            RowText := RowText + ';';

          RowText := RowText + EncodeCSVField(Grid.Cells[Column, Row]);
        end;
        Lines.Add(RowText);
      end;
      TFile.WriteAllText(FCSVFileNames[I], Lines.Text, TEncoding.UTF8);
    end;
  finally
    Lines.Free;
  end;
end;

/// <summary>
/// Saves the loaded workspace files to their respective directories.
/// </summary>
procedure TForm1.SaveWorkspaceFiles;
var
  JsonTab: TJsonEditorTab;
begin
  StoreActiveEditor;
  for JsonTab in FJsonTabs do
    if JsonTab.EditorRoot <> nil then
      SaveJsonFile(JsonTab.EditorRoot, JsonTab.FileName);
  SaveCSVFiles;
end;

/// <summary>
/// Finds a node in the JSON tree that matches the specified text.
/// </summary>
/// <param name="ANode">The root node to search from.</param>
/// <param name="AText">The text to search for.</param>
/// <param name="ASearchKeys">Indicates whether to search in keys.</param>
/// <returns>The found node, or nil if not found.</returns>
function TForm1.FindNode(ANode: TJsonEditorNode; const AText: string; ASearchKeys: Boolean): TJsonEditorNode;
var
  Child: TJsonEditorNode;
  SearchText: string;
  SearchValue: string;
begin
  if ANode = nil then
    Exit(nil);

  Result := nil;
  SearchText := UpperCase(AText);

  if ASearchKeys then
  begin
    if (ANode.Key <> '') and (Pos(SearchText, UpperCase(ANode.Key)) > 0) then
      Exit(ANode);
  end
  else if not ((ANode.Source is TJSONObject) or (ANode.Source is TJSONArray)) then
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

/// <summary>
/// Counts the number of nodes in the JSON tree.
/// </summary>
/// <param name="ANode">The root node to count from.</param>
/// <returns>The total number of nodes.</returns>
function TForm1.CountTreeNodes(ANode: TJsonEditorNode): Int64;
var
  Child: TJsonEditorNode;
begin
  Result := 1;
  for Child in ANode.Children do
    Inc(Result, CountTreeNodes(Child));
end;

/// <summary>
/// Builds a tree node for the specified JSON node.
/// </summary>
/// <param name="ANode">The JSON node to build the tree node for.</param>
/// <param name="AParent">The parent tree node.</param>
procedure TForm1.BuildTreeNode(ANode: TJsonEditorNode; AParent: TTreeNode);
var
  TreeNode: TTreeNode;
  Child: TJsonEditorNode;
  DisplayName: string;
begin
  if AParent = nil then
    if ANode.Source is TJSONObject then
      DisplayName := CURLY_BRACE
    else if ANode.Source is TJSONArray then
      DisplayName := SQUARE_BRACKET
    else
      DisplayName := ANode.ValueText
  else if ANode.Source is TJSONObject then
    DisplayName := ANode.Key// + ': ' + CURLY_BRACE
  else if ANode.Source is TJSONArray then
    DisplayName := ANode.Key// + ': ' + SQUARE_BRACKET
  else
    DisplayName := ANode.Key + ': ' + ANode.ValueText;

  TreeNode := FTreeView.Items.AddChild(AParent, DisplayName);
  TreeNode.Data := ANode;

  if FLoadingPanel.Visible and (FTotalTreeNodes > 0) then
    Inc(FBuiltTreeNodes);

  for Child in ANode.Children do
    BuildTreeNode(Child, TreeNode);
end;

/// <summary>
/// Handles the click event of the find button.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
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
  SearchKeys: Boolean;
  JsonTab: TJsonEditorTab;
  TargetJsonTab: TJsonEditorTab;
  Grid: TStringGrid;
  GridColumn: Integer;
  GridRow: Integer;
  Column: Integer;
  Row: Integer;
  FoundCSV: Boolean;
  I: Integer;
begin
  if (FJsonTabs.Count = 0) and (FCSVGrids.Count = 0) then
  begin
    MessageDlg('Open a workspace before searching.', mtInformation, [mbOK], 0);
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

    SearchKeys := SearchInGroup.ItemIndex = 0;
    StoreActiveEditor;
    Match := nil;
    TargetJsonTab := FActiveJsonTab;
    if TargetJsonTab <> nil then
      Match := FindNode(TargetJsonTab.EditorRoot, SearchText, SearchKeys);
    if Match = nil then
      for JsonTab in FJsonTabs do
        if JsonTab <> TargetJsonTab then
        begin
          Match := FindNode(JsonTab.EditorRoot, SearchText, SearchKeys);
          if Match <> nil then
          begin
            TargetJsonTab := JsonTab;
            Break;
          end;
        end;

    if Match <> nil then
    begin
      PageControl1.ActivePage := tsJSON;
      ActivateJsonTab(TargetJsonTab);
      pgJSON.ActivePage := TargetJsonTab.TabSheet;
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
      Exit;
    end;

    FoundCSV := False;
    Grid := nil;
    GridColumn := -1;
    GridRow := -1;
    for Grid in FCSVGrids do
    begin
      if SearchKeys then
      begin
        for Column := 0 to Grid.ColCount - 1 do
          if Pos(UpperCase(SearchText), UpperCase(Grid.Cells[Column, 0])) > 0 then
          begin
            GridColumn := Column;
            GridRow := 0;
            FoundCSV := True;
            Break;
          end;

        if not FoundCSV then
          for Row := 1 to Grid.RowCount - 1 do
            if Pos(UpperCase(SearchText), UpperCase(Grid.Cells[0, Row])) > 0 then
            begin
              GridColumn := 0;
              GridRow := Row;
              FoundCSV := True;
              Break;
            end;
      end
      else
        for Row := 1 to Grid.RowCount - 1 do
        begin
          for Column := 1 to Grid.ColCount - 1 do
            if Pos(UpperCase(SearchText), UpperCase(Grid.Cells[Column, Row])) > 0 then
            begin
              GridColumn := Column;
              GridRow := Row;
              FoundCSV := True;
              Break;
            end;
          if FoundCSV then
            Break;
        end;
      if FoundCSV then
        Break;
    end;

    if FoundCSV then
    begin
      PageControl1.ActivePage := tsStrings;
      pgCSV.ActivePage := Grid.Parent as TTabSheet;
      Grid.Col := GridColumn;
      Grid.Row := GridRow;
      Grid.SetFocus;
      Exit;
    end;

    if SearchKeys then
      MessageDlg('No matching key was found.', mtInformation, [mbOK], 0)
    else
      MessageDlg('No matching value was found.', mtInformation, [mbOK], 0);
  finally
    FindForm.Free;
  end;
end;

/// <summary>
/// Returns the currently selected JSON editor node, or nil if none is selected.
/// </summary>
/// <returns>The selected node, or nil if none is selected.</returns>
function TForm1.SelectedNode: TJsonEditorNode;
begin
  Result := nil;
  if (FTreeView <> nil) and (FTreeView.Selected <> nil) and (FTreeView.Selected.Data <> nil) then
    Result := TJsonEditorNode(FTreeView.Selected.Data);
end;

/// <summary>
/// Refreshes the JSON editor with the specified document.
/// </summary>
/// <param name="ADocument">The JSON document to display.</param>
procedure TForm1.RefreshEditor(var ADocument: TJSONValue);
var
  NewRoot: TJsonEditorNode;
  CurrentFile: string;
  Installed: Boolean;
  SelectedPath: TList<Integer>;
  SelectedTreeNode: TTreeNode;
  TreeNode: TTreeNode;
  I: Integer;
  ChildIndex: Integer;
begin
  NewRoot := nil;
  Installed := False;
  CurrentFile := FCurrentFile;
  SelectedPath := TList<Integer>.Create;

  try
    SelectedTreeNode := FTreeView.Selected;
    while SelectedTreeNode <> nil do
    begin
      SelectedPath.Add(SelectedTreeNode.Index);
      SelectedTreeNode := SelectedTreeNode.Parent;
    end;
    SelectedPath.Reverse;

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

      if SelectedPath.Count > 0 then
      begin
        TreeNode := FTreeView.Items[SelectedPath[0]];
        for I := 1 to SelectedPath.Count - 1 do
        begin
          ChildIndex := SelectedPath[I];
          if (TreeNode = nil) or (ChildIndex >= TreeNode.Count) then
          begin
            TreeNode := nil;
            Break;
          end;
          TreeNode := TreeNode.Item[ChildIndex];
        end;

        if TreeNode <> nil then
        begin
          SelectedTreeNode := TreeNode.Parent;
          while SelectedTreeNode <> nil do
          begin
            SelectedTreeNode.Expand(False);
            SelectedTreeNode := SelectedTreeNode.Parent;
          end;
          FTreeView.Selected := TreeNode;
          TreeNode.MakeVisible;
        end;
      end;

      FCurrentFile := CurrentFile;
      UpdateFindMenuItem;
      UpdateCaption;
      UpdateCartPreview;
    except
      NewRoot.Free;

      if Installed then
        ClearEditor;

      raise;
    end;
  finally
    SelectedPath.Free;
  end;
end;

/// <summary>
/// Loads a JSON file and displays its contents in the editor.
/// </summary>
/// <param name="AFileName">The path to the JSON file.</param>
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
    UpdateFindMenuItem;
    UpdateCaption;
    UpdateCartPreview;
  except
    NewRoot.Free;
    Parsed.Free;

    if Installed then
      ClearEditor(True);

    raise;
  end;
end;

procedure TForm1.UpdateCartPreview;
begin
  if FCartPreview = nil then
    Exit;

  FCartPreview.Visible := (FJsonDocument <> nil) and
    SameText(ExtractFileName(FCurrentFile), 'appstyleconfig.json');
  FCartPreview.Invalidate;
end;

procedure TForm1.CartPreviewPaint(Sender: TObject);
const
  ProductNames: array[0..3] of string = (
    'PALMOLIVE SHOWER GEL ANTISTRESS 500ML(4)',
    'JOHNSONS BABY SHAMPOO 200ML (8)',
    'DINE PULLED MENU GRAVY CHICKEN 85G',
    'WHITTAKERS CHUNKS CREAMY MILK 50G');
  OldPrices: array[0..3] of string = ('$13.58', '$6.89', '$3.38', '$3.49');
  CurrentPrices: array[0..3] of string = ('$8.97', '$5.99', '$3.14', '$3.49');
  Quantities: array[0..3] of string = ('2', '1', '2', '1');
  Thumbnails: array[0..3] of string = ('P', 'J', 'D', 'W');
var
  Canvas: TCanvas;
  ScreenRect, CardRect, ThumbnailRect, TitleRect, PriceRect: TRect;
  QuantityRect, ActionBarRect, SavingsRect, PayRect, TextRect: TRect;
  ScreenColorTop, ScreenColorBottom, PatternColor: TColor;
  QuantityColor, QuantitySurfaceColor, QuantityStrokeColor: TColor;
  SavingsColor, SavingsTextColor, PayColor, PayTextColor: TColor;
  ProductIndex, X, Y, RowHeight, RowGap, ActionBarHeight: Integer;
  ThumbnailWidth, QuantityWidth, QuantityHeight, ActiveWidth: Integer;
  SavingsWidth, AvailableWidth, ButtonHeight, CornerSize: Integer;
  OldPriceWidth, SavedDC: Integer;
  ScreenRegion: HRGN;
  ErrorPath: string;

  function RequireColor(const ADisplayName: string;
    const APath: array of string; out AColor: TColor): Boolean;
  begin
    Result := JsonColorAtPath(FJsonDocument, APath, AColor);
    if not Result then
      ErrorPath := ADisplayName;
  end;

  procedure DrawUnavailable;
  var
    PreviousDC: Integer;
  begin
    PreviousDC := SaveDC(Canvas.Handle);
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := clWhite;
    Canvas.Pen.Color := clWhite;
    Canvas.RoundRect(ScreenRect.Left, ScreenRect.Top, ScreenRect.Right,
      ScreenRect.Bottom, 18, 18);
    Canvas.Font.Name := 'Segoe UI';
    Canvas.Font.Size := 9;
    Canvas.Font.Color := clRed;
    TextRect := Rect(ScreenRect.Left + 12, ScreenRect.Top + 12,
      ScreenRect.Right - 12, ScreenRect.Bottom - 12);
    SetBkMode(Canvas.Handle, TRANSPARENT);
    DrawText(Canvas.Handle, PChar('Preview unavailable: invalid or missing ' +
      ErrorPath), -1, TextRect, DT_LEFT or DT_WORDBREAK or DT_NOPREFIX);
    if PreviousDC <> 0 then
      RestoreDC(Canvas.Handle, PreviousDC);
  end;

  procedure DrawVerticalGradient(const ARect: TRect;
    ATopColor, ABottomColor: TColor);
  var
    LineIndex, LineCount, Red, Green, Blue: Integer;
  begin
    LineCount := ARect.Bottom - ARect.Top;
    if LineCount <= 0 then
      Exit;
    for LineIndex := 0 to LineCount - 1 do
    begin
      Red := GetRValue(ATopColor) +
        MulDiv(GetRValue(ABottomColor) - GetRValue(ATopColor),
          LineIndex, Max(1, LineCount - 1));
      Green := GetGValue(ATopColor) +
        MulDiv(GetGValue(ABottomColor) - GetGValue(ATopColor),
          LineIndex, Max(1, LineCount - 1));
      Blue := GetBValue(ATopColor) +
        MulDiv(GetBValue(ABottomColor) - GetBValue(ATopColor),
          LineIndex, Max(1, LineCount - 1));
      Canvas.Pen.Color := RGB(Red, Green, Blue);
      Canvas.MoveTo(ARect.Left, ARect.Top + LineIndex);
      Canvas.LineTo(ARect.Right, ARect.Top + LineIndex);
    end;
  end;

  procedure DrawMinus(const ARect: TRect);
  var
    CenterY: Integer;
  begin
    CenterY := (ARect.Top + ARect.Bottom) div 2;
    Canvas.Pen.Color := PayTextColor;
    Canvas.Pen.Width := 2;
    Canvas.MoveTo(ARect.Left + 8, CenterY);
    Canvas.LineTo(ARect.Right - 8, CenterY);
    Canvas.Pen.Width := 1;
  end;

  procedure DrawTrash(const ARect: TRect);
  var
    CenterX, CenterY: Integer;
  begin
    CenterX := (ARect.Left + ARect.Right) div 2;
    CenterY := (ARect.Top + ARect.Bottom) div 2;
    Canvas.Pen.Color := PayTextColor;
    Canvas.Pen.Width := 1;
    Canvas.MoveTo(CenterX - 5, CenterY - 5);
    Canvas.LineTo(CenterX + 5, CenterY - 5);
    Canvas.MoveTo(CenterX - 3, CenterY - 7);
    Canvas.LineTo(CenterX + 3, CenterY - 7);
    Canvas.MoveTo(CenterX - 2, CenterY - 9);
    Canvas.LineTo(CenterX + 2, CenterY - 9);
    Canvas.Brush.Style := bsClear;
    Canvas.Rectangle(CenterX - 4, CenterY - 4, CenterX + 4, CenterY + 7);
    Canvas.MoveTo(CenterX - 1, CenterY - 2);
    Canvas.LineTo(CenterX - 1, CenterY + 4);
    Canvas.MoveTo(CenterX + 2, CenterY - 2);
    Canvas.LineTo(CenterX + 2, CenterY + 4);
  end;

begin
  if not FCartPreview.Visible or (FJsonDocument = nil) then
    Exit;

  Canvas := TPaintBox(Sender).Canvas;
  ScreenRect := Rect((TPaintBox(Sender).ClientWidth * 35) div 368,
    (TPaintBox(Sender).ClientHeight * 104) div 693,
    (TPaintBox(Sender).ClientWidth * 328) div 368,
    (TPaintBox(Sender).ClientHeight * 574) div 693);
  if (ScreenRect.Right <= ScreenRect.Left) or
    (ScreenRect.Bottom <= ScreenRect.Top) then
    Exit;

  ErrorPath := '';
  if not RequireColor('style.components.cart.background.backgroundColors[0]',
      ['style', 'components', 'cart', 'background', 'backgroundColors', '0'],
      ScreenColorTop) or
    not RequireColor('style.components.cart.background.backgroundColors[1]',
      ['style', 'components', 'cart', 'background', 'backgroundColors', '1'],
      ScreenColorBottom) or
    not RequireColor('style.components.cart.background.shapesColors[0]',
      ['style', 'components', 'cart', 'background', 'shapesColors', '0'],
      PatternColor) or
    not RequireColor('style.components.cart.quantityButton.decrementButtonStyle.backgroundColor',
      ['style', 'components', 'cart', 'quantityButton', 'decrementButtonStyle', 'backgroundColor'],
      QuantityColor) or
    not RequireColor('style.components.cart.productItem.quantityButton.surface.backgroundColor',
      ['style', 'components', 'cart', 'productItem', 'quantityButton', 'surface', 'backgroundColor'],
      QuantitySurfaceColor) or
    not RequireColor('style.components.cart.productItem.quantityButton.surface.strokeColor',
      ['style', 'components', 'cart', 'productItem', 'quantityButton', 'surface', 'strokeColor'],
      QuantityStrokeColor) or
    not RequireColor('style.colors.primaryLight',
      ['style', 'colors', 'primaryLight'], SavingsColor) or
    not RequireColor('style.colors.onPrimaryLight',
      ['style', 'colors', 'onPrimaryLight'], SavingsTextColor) or
    not RequireColor('style.colors.primary',
      ['style', 'colors', 'primary'], PayColor) or
    not RequireColor('style.colors.onPrimary',
      ['style', 'colors', 'onPrimary'], PayTextColor) then
  begin
    DrawUnavailable;
    Exit;
  end;

  SavedDC := SaveDC(Canvas.Handle);
  ScreenRegion := CreateRoundRectRgn(ScreenRect.Left, ScreenRect.Top,
    ScreenRect.Right, ScreenRect.Bottom, 20, 20);
  if ScreenRegion <> 0 then
    SelectClipRgn(Canvas.Handle, ScreenRegion);

  Canvas.Pen.Style := psSolid;
  SetBkMode(Canvas.Handle, TRANSPARENT);
  DrawVerticalGradient(ScreenRect, ScreenColorTop, ScreenColorBottom);
  Canvas.Pen.Color := PatternColor;
  Canvas.Pen.Width := 1;
  Canvas.Brush.Style := bsClear;
  Y := ScreenRect.Top + 14;
  while Y < ScreenRect.Bottom do
  begin
    X := ScreenRect.Left + 12 + ((Y div 24) mod 2) * 12;
    while X < ScreenRect.Right do
    begin
      Canvas.Ellipse(X, Y, X + 7, Y + 7);
      Canvas.MoveTo(X + 10, Y + 3);
      Canvas.LineTo(X + 17, Y + 3);
      Inc(X, 36);
    end;
    Inc(Y, 32);
  end;

  RowHeight := Max(1, (ScreenRect.Bottom - ScreenRect.Top) * 23 div 100);
  RowGap := Max(3, (ScreenRect.Bottom - ScreenRect.Top) * 2 div 100);
  ActionBarHeight := Max(42, (ScreenRect.Bottom - ScreenRect.Top) * 15 div 100);
  ThumbnailWidth := Max(28, (ScreenRect.Right - ScreenRect.Left) * 21 div 100);
  QuantityWidth := Max(48, (ScreenRect.Right - ScreenRect.Left) * 24 div 100);
  QuantityHeight := Max(23, RowHeight * 31 div 100);
  CornerSize := Max(6, RowHeight div 5);

  for ProductIndex := 0 to High(ProductNames) do
  begin
    CardRect := Rect(ScreenRect.Left + 8,
      ScreenRect.Top + 8 + ProductIndex * (RowHeight + RowGap),
      ScreenRect.Right - 8,
      ScreenRect.Top + 8 + ProductIndex * (RowHeight + RowGap) + RowHeight);
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := clWhite;
    Canvas.Pen.Color := clWhite;
    Canvas.RoundRect(CardRect.Left, CardRect.Top, CardRect.Right,
      CardRect.Bottom, CornerSize, CornerSize);

    ThumbnailRect := Rect(CardRect.Left + 8, CardRect.Top + 8,
      CardRect.Left + 8 + ThumbnailWidth,
      CardRect.Bottom - 8);
    Canvas.Brush.Color := clWhite;
    Canvas.Pen.Color := PatternColor;
    Canvas.RoundRect(ThumbnailRect.Left, ThumbnailRect.Top,
      ThumbnailRect.Right, ThumbnailRect.Bottom, 9, 9);
    Canvas.Font.Name := 'Segoe UI';
    Canvas.Font.Size := 13;
    Canvas.Font.Style := [fsBold];
    Canvas.Font.Color := QuantityColor;
    TextRect := ThumbnailRect;
    DrawText(Canvas.Handle, PChar(Thumbnails[ProductIndex]), -1, TextRect,
      DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);

    TitleRect := Rect(ThumbnailRect.Right + 6, CardRect.Top + 7,
      CardRect.Right - 7, CardRect.Bottom - QuantityHeight - 15);
    Canvas.Font.Size := 9;
    Canvas.Font.Style := [fsBold];
    Canvas.Font.Color := clBlack;
    DrawText(Canvas.Handle, PChar(ProductNames[ProductIndex]), -1, TitleRect,
      DT_LEFT or DT_WORDBREAK or DT_END_ELLIPSIS or DT_NOPREFIX);

    PriceRect := Rect(ThumbnailRect.Right + 6,
      CardRect.Bottom - QuantityHeight - 9,
      CardRect.Left + (CardRect.Right - CardRect.Left) * 57 div 100,
      CardRect.Bottom - 5);
    Canvas.Font.Size := 8;
    Canvas.Font.Style := [fsBold];
    Canvas.Font.Color := clGray;
    Canvas.Brush.Style := bsClear;
    Canvas.TextOut(PriceRect.Left, PriceRect.Top, OldPrices[ProductIndex]);
    OldPriceWidth := Canvas.TextWidth(OldPrices[ProductIndex]);
    Canvas.Pen.Color := clGray;
    Canvas.MoveTo(PriceRect.Left, PriceRect.Top + Canvas.TextHeight('0') div 2);
    Canvas.LineTo(PriceRect.Left + OldPriceWidth,
      PriceRect.Top + Canvas.TextHeight('0') div 2);
    Canvas.Font.Size := 10;
    Canvas.Font.Color := clBlack;
    Canvas.TextOut(PriceRect.Left + OldPriceWidth + 4, PriceRect.Top - 1,
      CurrentPrices[ProductIndex]);

    QuantityRect := Rect(CardRect.Right - QuantityWidth - 7,
      CardRect.Bottom - QuantityHeight - 7, CardRect.Right - 7,
      CardRect.Bottom - 7);
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := QuantitySurfaceColor;
    Canvas.Pen.Color := QuantityStrokeColor;
    Canvas.RoundRect(QuantityRect.Left, QuantityRect.Top, QuantityRect.Right,
      QuantityRect.Bottom, 9, 9);
    ActiveWidth := (QuantityRect.Right - QuantityRect.Left) div 2;
    Canvas.Brush.Color := QuantityColor;
    Canvas.Pen.Color := QuantityColor;
    Canvas.RoundRect(QuantityRect.Left, QuantityRect.Top,
      QuantityRect.Left + ActiveWidth, QuantityRect.Bottom, 9, 9);
    TextRect := Rect(QuantityRect.Left, QuantityRect.Top,
      QuantityRect.Left + ActiveWidth, QuantityRect.Bottom);
    if ProductIndex = 1 then
      DrawTrash(TextRect)
    else
      DrawMinus(TextRect);
    TextRect := Rect(QuantityRect.Left + ActiveWidth, QuantityRect.Top,
      QuantityRect.Right, QuantityRect.Bottom);
    Canvas.Font.Size := 9;
    Canvas.Font.Style := [fsBold];
    Canvas.Font.Color := clBlack;
    DrawText(Canvas.Handle, PChar(Quantities[ProductIndex]), -1, TextRect,
      DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);
  end;

  ActionBarRect := Rect(ScreenRect.Left, ScreenRect.Bottom - ActionBarHeight,
    ScreenRect.Right, ScreenRect.Bottom + 2);
  Canvas.Brush.Color := clWhite;
  Canvas.Pen.Color := clWhite;
  Canvas.RoundRect(ActionBarRect.Left, ActionBarRect.Top,
    ActionBarRect.Right, ActionBarRect.Bottom, 22, 22);
  ButtonHeight := Max(28, ActionBarHeight - 17);
  AvailableWidth := ScreenRect.Right - ScreenRect.Left - 24;
  SavingsWidth := (AvailableWidth - 6) * 39 div 100;
  SavingsRect := Rect(ScreenRect.Left + 12,
    ActionBarRect.Top + (ActionBarHeight - ButtonHeight) div 2,
    ScreenRect.Left + 12 + SavingsWidth,
    ActionBarRect.Top + (ActionBarHeight - ButtonHeight) div 2 + ButtonHeight);
  PayRect := Rect(SavingsRect.Right + 6, SavingsRect.Top,
    ScreenRect.Right - 12, SavingsRect.Bottom);

  Canvas.Brush.Color := SavingsColor;
  Canvas.Pen.Color := SavingsColor;
  Canvas.RoundRect(SavingsRect.Left, SavingsRect.Top, SavingsRect.Right,
    SavingsRect.Bottom, 20, 20);
  Canvas.Font.Name := 'Segoe UI';
  Canvas.Font.Size := 8;
  Canvas.Font.Style := [fsBold];
  Canvas.Font.Color := SavingsTextColor;
  TextRect := SavingsRect;
  InflateRect(TextRect, -5, -2);
  DrawText(Canvas.Handle, PChar('Savings' + sLineBreak + '$5.75'), -1,
    TextRect, DT_CENTER or DT_VCENTER or DT_WORDBREAK or DT_NOPREFIX);

  Canvas.Brush.Color := PayColor;
  Canvas.Pen.Color := PayColor;
  Canvas.RoundRect(PayRect.Left, PayRect.Top, PayRect.Right, PayRect.Bottom,
    20, 20);
  Canvas.Font.Size := 9;
  Canvas.Font.Style := [fsBold];
  Canvas.Font.Color := PayTextColor;
  TextRect := PayRect;
  InflateRect(TextRect, -4, 0);
  DrawText(Canvas.Handle, PChar('Pay $22.48'), -1, TextRect,
    DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);

  if SavedDC <> 0 then
    RestoreDC(Canvas.Handle, SavedDC);
  if SavedDC = 0 then
    SelectClipRgn(Canvas.Handle, 0);
  if ScreenRegion <> 0 then
    DeleteObject(ScreenRegion);
end;

/// <summary>
/// Handles the mouse down event of the tree view.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
/// <param name="Button">The mouse button that was clicked.</param>
/// <param name="Shift">The shift state.</param>
/// <param name="X">The x-coordinate of the mouse click.</param>
/// <param name="Y">The y-coordinate of the mouse click.</param>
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

/// <summary>
/// Handles the enter event of the tree view.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
procedure TForm1.TreeViewEnter(Sender: TObject);
begin
  ActivateTreeView(Sender as TTreeView);
end;

/// <summary>
/// Handles the custom draw item event of the tree view.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
/// <param name="Node">The tree node to draw.</param>
/// <param name="State">The state of the tree node.</param>
/// <param name="DefaultDraw">A value indicating whether to use the default drawing behavior.</param>
procedure TForm1.TreeViewCustomDrawItem(Sender: TCustomTreeView; Node: TTreeNode; State: TCustomDrawState; var DefaultDraw: Boolean);
  function convertColor(const ColorText: string): TColor;
  var
    Red, Green, Blue: Integer;
  begin
    if LowerCase(ColorText) = '#ffffff' then
      Exit(clBlack);

    Red   := StrToIntDef('$' + Copy(ColorText, 2, 2), 0);
    Green := StrToIntDef('$' + Copy(ColorText, 4, 2), 0);
    Blue  := StrToIntDef('$' + Copy(ColorText, 6, 2), 0);

    Result := RGB(Red, Green, Blue);
  end;
var
  JsonNode: TJsonEditorNode;
begin
  DefaultDraw := True;
  if (Node = nil) or (Node.Data = nil) or (cdsSelected in State) then
    Exit;

  JsonNode := TJsonEditorNode(Node.Data);
  if JsonNode.Source is TJSONNumber then
    Sender.Canvas.Font.Color := clRed
  else if JsonNode.Source is TJSONString then
  begin
    if (Length(TJSONString(JsonNode.Source).Value) = 7) and (TJSONString(JsonNode.Source).Value[1] = '#') then
      Sender.Canvas.Font.Color := convertColor(TJSONString(JsonNode.Source).Value)
    else
      Sender.Canvas.Font.Color := clBlue;
  end
  else if JsonNode.Source is TJSONBool then
    if TJSONBool(JsonNode.Source).AsBoolean then
      Sender.Canvas.Font.Color := clGreen //true
    else
      Sender.Canvas.Font.Color := clGray; //false
end;

/// <summary>
/// Handles the popup event of the popup menu.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
procedure TForm1.PopupMenuPopup(Sender: TObject);
var
  Node: TJsonEditorNode;
  TreeNode: TTreeNode;
begin
  Node := SelectedNode;
  FEditValueMenuItem.Enabled := (Node <> nil) and ((Node.Source is TJSONString) or (Node.Source is TJSONNumber) or (Node.Source is TJSONBool));
  FAddArrayItemMenuItem.Enabled := (Node <> nil) and (Node.Source is TJSONArray);

  if FTreeView <> nil then
    TreeNode := FTreeView.Selected
  else
    TreeNode := nil;
  FDeleteArrayItemMenuItem.Enabled := (TreeNode <> nil) and (TreeNode.Parent <> nil) and (TreeNode.Parent.Data <> nil) and (TJsonEditorNode(TreeNode.Parent.Data).Source is TJSONArray);
end;

/// <summary>
/// Handles the edit value click event.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
procedure TForm1.EditValueClick(Sender: TObject);
var
  Node: TJsonEditorNode;
  JsonText: string;
  ColorText: string;
  ColorDialog: TColorDialog;
  Red, Green, Blue: Integer;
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

  //color picker for hex color values
  if (Node.Source is TJSONString) and (Length(TJSONString(Node.Source).Value) = 7) and (TJSONString(Node.Source).Value[1] = '#') then
  begin
    ColorText := TJSONString(Node.Source).Value;
    ColorDialog := TColorDialog.Create(Self);
    try
      ColorDialog.Color := clBlack;
      if TryStrToInt('$' + Copy(ColorText, 2, 2), Red) and
         TryStrToInt('$' + Copy(ColorText, 4, 2), Green) and
         TryStrToInt('$' + Copy(ColorText, 6, 2), Blue) then
        ColorDialog.Color := RGB(Red, Green, Blue);
      ColorDialog.Options := ColorDialog.Options + [cdFullOpen];
      if not ColorDialog.Execute then
        Exit;

      JsonText := '"#' +
        IntToHex(GetRValue(ColorDialog.Color), 2) +
        IntToHex(GetGValue(ColorDialog.Color), 2) +
        IntToHex(GetBValue(ColorDialog.Color), 2) + '"';
    finally
      ColorDialog.Free;
    end;
  end
  else if not InputQuery('Edit JSON value', 'Enter a JSON value of the same type:', JsonText) then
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

/// <summary>
/// Handles the add array item click event.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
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

/// <summary>
/// Handles the delete array item click event.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
procedure TForm1.DeleteArrayItemClick(Sender: TObject);
var
  TreeNode: TTreeNode;
  ArrayNode: TJsonEditorNode;
  ItemNode: TJsonEditorNode;
  I: Integer;
  ItemIndex: Integer;
  UpdatedDocument: TJSONValue;
begin
  if FTreeView = nil then
    Exit;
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

/// <summary>
/// Handles the open menu item click event.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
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
      StagingDirectory := TPath.Combine(TPath.GetTempPath, 'Shopreme-configurator-' + TPath.GetRandomFileName);
      try
        try
          Screen.Cursor := crHourGlass;
          Label1.Visible := False;
          FLoadingLabel.Caption := 'Extracting and preparing ZIP...';
          FLoadingProgress.Visible := False;
          with FLoadingPanel do
          begin
            SetBounds((Self.ClientWidth - Width) div 2, (Self.ClientHeight - Height) div 2, Width, Height);
            Visible := True;
            BringToFront;
            Repaint;
          end;
          TDirectory.CreateDirectory(StagingDirectory);

          Archive := TZipFile.Create;
          try
            Archive.Open(Dialog.FileName, zmRead);
            RootPrefix := IncludeTrailingPathDelimiter(TPath.GetFullPath(StagingDirectory));
            for I := 0 to Archive.FileCount - 1 do
            begin
              Header := Archive.FileInfo[I];
              EntryName := Archive.FileNames[I];
              if TZipFile.GetUTF8PathFromExtraField(Header, UnicodeEntryName) then
                EntryName := UnicodeEntryName;
              EntryName := StringReplace(EntryName, '/', '\', [rfReplaceAll]);
              if (EntryName = '') or (Pos(':', EntryName) > 0) or
                (Pos(#0, EntryName) > 0) or
                (TFileAttribute.faSymLink in Header.FileAttributes) 
              then
                raise Exception.Create('The ZIP contains an unsafe entry.');

              EntryPath := TPath.GetFullPath(
                TPath.Combine(StagingDirectory, EntryName));
              if not SameText(Copy(EntryPath, 1, Length(RootPrefix)), RootPrefix) then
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
          PopulateFontList(FWorkingDirectory);
          FWelcomeLabel.Visible := False;
          pgJSON.Visible := True;

          try
            TDirectory.Delete(OldDirectory, True);
          except
            on E: Exception do
              MessageDlg('The ZIP was opened, but the previous temporary workspace could not be removed:' + sLineBreak + E.Message, mtWarning, [mbOK], 0);
          end;
        except
          on E: Exception do
            MessageDlg('Could not open the ZIP file:' + sLineBreak + E.Message, mtError, [mbOK], 0);
        end;
      finally
        if StagingDirectory <> '' then
          try
            if TDirectory.Exists(StagingDirectory) then
              TDirectory.Delete(StagingDirectory, True);
          except
            on E: Exception do
              MessageDlg('Could not remove the temporary workspace:' + sLineBreak + E.Message, mtWarning, [mbOK], 0);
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

/// <summary>
/// Handles the save menu item click event.
/// </summary>
/// <param name="Sender">The sender of the event.</param>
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
      MessageDlg('Could not save the ZIP file:' + sLineBreak + E.Message, mtError, [mbOK], 0);
  end;
end;

end.
