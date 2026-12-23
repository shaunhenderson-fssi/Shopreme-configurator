# Shopreme configurator

This is a desktop application for opening, inspecting, editing, and
saving Shopreme configuration ZIP archives on Windows. It is built with Delphi and the
VCL, and presents the JSON configurations in an expandable tree.

The application is intended for configuration files and other human-readable
JSON data. It starts with empty configuration trees and a built-in handheld
preview; the sample cart appears when an `appstyleconfig.json` is open.

## Features

- Open a `.zip` workspace through **File > Open ZIP...**. Its contents are
  extracted into a temporary working folder.
- Load the Unlocking Station and AppStyle configurations into their respective
  tree views when a ZIP is opened.
- List PNG files from the extracted ZIP and preview the selected image with its
  pixel dimensions.
- Preview a sample cart on the built-in handheld, using cart and button colors
  from the active `appstyleconfig.json`. Editing those colors refreshes the
  preview.
- Use illustrative product names, prices, and thumbnail initials in the cart
  preview; product content and product images are not supplied by the style
  configuration.
- Show a wait message and busy cursor while preparing a file, with progress
  while building its tree.
- Browse objects and nested arrays in a tree view.
- Search keys or values with **Edit > Find** or **Ctrl+F**.
- Expand and collapse objects and arrays.
- Edit string, number, and boolean values.
- Add string, number, boolean, null, array, or object values to an array.
- Delete an item selected inside an array.
- Save all files from the working folder back to the opened ZIP.
- Preserve JSON value types and nested structure.
- Display an error instead of applying an invalid edit.

## Using the application

1. Start `Shopreme_configurator.exe`. The configuration trees and image list
    are empty; the handheld preview shows no cart until an AppStyle
    configuration is loaded.
2. Choose **File > Open ZIP...** to select a `.zip` workspace. The archive is
   extracted into a temporary working folder, both configurations are loaded
   from its root, and its PNG files are listed for preview. The built-in
   handheld displays a sample cart styled from `appstyleconfig.json`; changes
   to the cart's configured colors are reflected immediately. Select a PNG to
   display it and its width and height in pixels. The archive name appears in
   the window caption.
3. Select a tree view to work with that configuration. **File > Save ZIP**
   writes both edited configurations into the working folder and compresses
   the entire folder into the opened ZIP.
4. Browse the tree:
   - `{}:` identifies an object.
   - `[]:` identifies an array.
   - Array items are shown with indexes such as `[0]`, `[1]`, and `[2]`.
   - Scalar values are shown as `key: value`.
   - Roots with more than 500 immediate items start collapsed; expand them as
     needed.
5. Press **Ctrl+F** (or choose **Edit > Find**) to search for text in keys or
   values. Search is case-insensitive and matches partial text. A match is
   selected in the tree, with its containing objects and arrays expanded. If
   there is no match, the application displays a message.
6. Use one of these methods to edit a string, number, or boolean:
   - Double-click the value.
   - Right-click the value and choose **Edit value...**.
7. For strings formatted as `#RRGGBB`, choose a color in the color picker.
   For other values, enter the replacement using JSON syntax. For example:
   - String: `"new text"`
   - Number: `42` or `-2.75e2`
   - Boolean: `true` or `false`
8. To add an array item, right-click the array node and choose
   **Add array item...**, then enter any valid JSON value.
9. To delete an array item, right-click the item and choose
   **Delete array item**.
10. Choose **File > Save ZIP** to save the workspace ZIP.

An archive must contain `appstyleconfig.json` and
`unlockingstation-appstyleconfig.json` in its root folder. Unsafe archive paths,
invalid JSON, or invalid edits are rejected with an error message.

### Current editing scope

The tree view is an editor for values and array items, rather than a general
JSON text editor. It can edit existing string, number, and boolean values and
modify array contents. Null values are displayed but cannot be edited. Object
keys and the structure of objects cannot currently be renamed or rearranged
from the interface.

## Running a build

### Prerequisites

- Windows
- Embarcadero RAD Studio or a Delphi installation that provides `msbuild.exe`
  and the Delphi VCL

Open a RAD Studio command prompt in the project directory, then run:

```powershell
msbuild.exe JSON_Viewer.dproj /t:Build /p:Config=Release /p:Platform=Win32
```

The Win32 executable is written to:

```text
Win32\Release\Shopreme-configurator.exe
```

For a Debug build, replace `Release` with `Debug`.

To build a 64-bit target, use `Platform=Win64` if that configuration is
available in your RAD Studio installation. The output is then placed under
`Win64\Release` or `Win64\Debug`.

## Automated tests

The model and save behavior are covered by a standalone console test program,
with no GUI or third-party test framework required.

See [TESTING.md](TESTING.md) for the commands and test coverage.

## Developer overview

The project is organized around a small JSON editor model and a VCL form:

- [JSON_Viewer.dpr](JSON_Viewer.dpr) - application entry point.
- [Unit1.pas](Unit1.pas) - VCL form, menu actions, tree view, dialogs, and file
  open/save handling.
- [Unit1.dfm](Unit1.dfm) - form and menu layout.
- [JsonEditorModel.pas](JsonEditorModel.pas) - JSON tree model and pure model
  operations used to edit, add, delete, rebuild, and save JSON.
- [tests/JsonEditorModelTests.dpr](tests/JsonEditorModelTests.dpr) -
  standalone model and round-trip test runner.
- [example.json](example.json) - example data that can be opened in the app.

`JsonEditorModel.pas` converts the Delphi `TJSONValue` document into
`TJsonEditorNode` objects. Each node points to the source value and, for
objects and arrays, owns child editor nodes. When the application makes a
change, it validates the replacement, rebuilds a new `TJSONValue` document, and
refreshes the tree.

The save operation rebuilds the complete JSON document and writes UTF-8 text
with two-space indentation and CRLF line endings.