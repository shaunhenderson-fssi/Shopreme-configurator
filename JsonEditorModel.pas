unit JsonEditorModel;

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections, System.JSON,
  System.IOUtils;

type
  TJsonEditorNode = class
  public
    Key: string;
    Source: TJSONValue;
    Children: TObjectList<TJsonEditorNode>;
    ValueText: string;
    constructor Create(const AKey: string; ASource: TJSONValue);
    destructor Destroy; override;
  end;

function CreateEditorNode(ASource: TJSONValue; const AKey: string): TJsonEditorNode;
function BuildJson(ANode: TJsonEditorNode): TJSONValue;
function BuildJsonWithValue(ARoot, ANode: TJsonEditorNode; const AValueText: string): TJSONValue;
function BuildJsonWithArrayItem(ARoot, AArrayNode: TJsonEditorNode; const AValueText: string): TJSONValue;
function BuildJsonWithoutArrayItem(ARoot, AArrayNode: TJsonEditorNode; AItemIndex: Integer): TJSONValue;
procedure SaveJsonFile(ARoot: TJsonEditorNode; const AFileName: string);

implementation

constructor TJsonEditorNode.Create(const AKey: string; ASource: TJSONValue);
begin
  inherited Create;
  Key := AKey;
  Source := ASource;
  Children := TObjectList<TJsonEditorNode>.Create(True);
  if not ((ASource is TJSONObject) or (ASource is TJSONArray)) then
  begin
    if not (ASource is TJSONNumber) and (ASource is TJSONString) then
      //ValueText := ASource.ToJSON;
      ValueText := '"' + TJSONString(ASource).Value + '"' //decodes unicode characters e.g. "\u00b7" becomes "·"
    else 
      ValueText := TJSONString(ASource).Value;
  end;
end;

destructor TJsonEditorNode.Destroy;
begin
  Children.Free;
  inherited;
end;

function CreateEditorNode(ASource: TJSONValue;
  const AKey: string): TJsonEditorNode;
var
  Pair: TJSONPair;
  I: Integer;
begin
  Result := TJsonEditorNode.Create(AKey, ASource);
  try
    if ASource is TJSONObject then
      for Pair in TJSONObject(ASource) do
        Result.Children.Add(CreateEditorNode(Pair.JsonValue, Pair.JsonString.Value))
    else if ASource is TJSONArray then
      for I := 0 to TJSONArray(ASource).Count - 1 do
        Result.Children.Add(CreateEditorNode(TJSONArray(ASource).Items[I], '[' + IntToStr(I) + ']'));
  except
    Result.Free;
    raise;
  end;
end;

function BuildJson(ANode: TJsonEditorNode): TJSONValue;
var
  Child: TJsonEditorNode;
  ParsedValue: TJSONValue;
  ExpectedType: string;
begin
  if ANode.Source is TJSONObject then
  begin
    Result := TJSONObject.Create;
    try
      for Child in ANode.Children do
        TJSONObject(Result).AddPair(Child.Key, BuildJson(Child));
    except
      Result.Free;
      raise;
    end;
  end
  else if ANode.Source is TJSONArray then
  begin
    Result := TJSONArray.Create;
    try
      for Child in ANode.Children do
        TJSONArray(Result).AddElement(BuildJson(Child));
    except
      Result.Free;
      raise;
    end;
  end
  else
  begin
    ParsedValue := TJSONObject.ParseJSONValue(ANode.ValueText);
    if ANode.Source is TJSONString then
      ExpectedType := 'string'
    else if ANode.Source is TJSONNumber then
      ExpectedType := 'number'
    else if ANode.Source is TJSONBool then
      ExpectedType := 'boolean'
    else
      ExpectedType := 'null';

    if (ParsedValue = nil) or
      ((ANode.Source is TJSONString) and not (ParsedValue is TJSONString)) or
      ((ANode.Source is TJSONNumber) and not (ParsedValue is TJSONNumber)) or
      ((ANode.Source is TJSONBool)   and not (ParsedValue is TJSONBool)) or
      ((ANode.Source is TJSONNull)   and not (ParsedValue is TJSONNull)) then
    begin
      ParsedValue.Free;
      raise Exception.CreateFmt('"%s" must contain a valid JSON %s.', [ANode.Key, ExpectedType]);
    end;
    Result := ParsedValue;
  end;
end;

function FindJsonValue(ANode, ATargetNode: TJsonEditorNode; AJsonValue: TJSONValue): TJSONValue;
var
  I: Integer;
  ChildJsonValue: TJSONValue;
begin
  if ANode = ATargetNode then
    Exit(AJsonValue);

  Result := nil;
  for I := 0 to ANode.Children.Count - 1 do
  begin
    if ANode.Source is TJSONObject then
      ChildJsonValue := TJSONObject(AJsonValue).Pairs[I].JsonValue
    else if ANode.Source is TJSONArray then
      ChildJsonValue := TJSONArray(AJsonValue).Items[I]
    else
      Exit;

    Result := FindJsonValue(ANode.Children[I], ATargetNode, ChildJsonValue);
    if Result <> nil then
      Exit;
  end;
end;

function BuildJsonWithValue(ARoot, ANode: TJsonEditorNode; const AValueText: string): TJSONValue;
var
  OldValueText: string;
begin
  if (ANode = nil) or
    not ((ANode.Source is TJSONString) or (ANode.Source is TJSONNumber) or (ANode.Source is TJSONBool)) then
    raise Exception.Create('Only string, number, and boolean values can be edited.');

  OldValueText := ANode.ValueText;
  ANode.ValueText := AValueText;
  try
    Result := BuildJson(ARoot);
  finally
    ANode.ValueText := OldValueText;
  end;
end;

function BuildJsonWithArrayItem(ARoot, AArrayNode: TJsonEditorNode;
  const AValueText: string): TJSONValue;
var
  NewItem: TJSONValue;
  TargetArray: TJSONValue;
begin
  if (AArrayNode = nil) or not (AArrayNode.Source is TJSONArray) then
    raise Exception.Create('The selected node is not a JSON array.');

  NewItem := TJSONObject.ParseJSONValue(AValueText);
  if NewItem = nil then
    raise Exception.Create('Enter a valid JSON value (for example, "text", 42, true, null, [], or {}).');
  try
    Result := BuildJson(ARoot);
    try
      TargetArray := FindJsonValue(ARoot, AArrayNode, Result);
      if not (TargetArray is TJSONArray) then
        raise Exception.Create('Could not locate the selected JSON array.');
      TJSONArray(TargetArray).AddElement(NewItem);
      NewItem := nil;
    except
      Result.Free;
      raise;
    end;
  finally
    NewItem.Free;
  end;
end;

function BuildJsonWithoutArrayItem(ARoot, AArrayNode: TJsonEditorNode;
  AItemIndex: Integer): TJSONValue;
var
  TargetArray: TJSONValue;
  RemovedItem: TJSONValue;
begin
  if (AArrayNode = nil) or not (AArrayNode.Source is TJSONArray) then
    raise Exception.Create('The selected node is not a JSON array.');
  if (AItemIndex < 0) or (AItemIndex >= AArrayNode.Children.Count) then
    raise Exception.Create('Could not locate the selected array item.');

  Result := BuildJson(ARoot);
  try
    TargetArray := FindJsonValue(ARoot, AArrayNode, Result);
    if not (TargetArray is TJSONArray) then
      raise Exception.Create('Could not locate the selected JSON array.');
    RemovedItem := TJSONArray(TargetArray).Remove(AItemIndex);
    if RemovedItem = nil then
      raise Exception.Create('Could not remove the selected array item.');
    RemovedItem.Free;
  except
    Result.Free;
    raise;
  end;
end;

procedure SaveJsonFile(ARoot: TJsonEditorNode; const AFileName: string);
var
  Json: TJSONValue;
begin
  Json := BuildJson(ARoot);
  try
    TFile.WriteAllText(AFileName, AdjustLineBreaks(Json.Format(2),
      tlbsCRLF), TEncoding.UTF8);
  finally
    Json.Free;
  end;
end;

end.
