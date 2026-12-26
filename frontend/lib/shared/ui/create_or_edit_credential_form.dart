import 'package:cliq/modules/credentials/model/credential_type.model.dart';
import 'package:cliq/modules/credentials/provider/credential_service.provider.dart';
import 'package:cliq/modules/keys/provider/key.provider.dart';
import 'package:cliq/modules/keys/provider/key_service.provider.dart';
import 'package:cliq/modules/keys/ui/create_or_edit_key_sheet.dart';
import 'package:cliq/shared/data/database.dart';
import 'package:cliq/shared/extension/async_snapshot.extension.dart';
import 'package:cliq/shared/hook/use_memoized_future.dart';
import 'package:cliq/shared/utils/autocomplete_utils.dart';
import 'package:cliq/shared/utils/commons.dart';
import 'package:cliq/shared/utils/validators.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:forui_hooks/forui_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// Helper class to define allowed credential types and their properties.
enum _AllowedCredentialType {
  password(
    type: .password,
    icon: LucideIcons.rectangleEllipsis,
    singleInstance: true,
  ),
  key(type: .key, icon: LucideIcons.keyRound);

  final CredentialType type;
  final IconData icon;

  /// Whether only a single instance of this credential type is allowed.
  final bool singleInstance;

  new({required this.type, required this.icon, this.singleInstance = false});

  String getDisplayName(BuildContext context) {
    return switch (this) {
      .password => 'forms.credentials.auth.password'.tr(),
      .key => 'forms.credentials.auth.private_key'.tr(),
    };
  }
}

final class _CredentialData {
  final DbId? id;
  final CredentialType type;
  final TextEditingController _passwordTextController = TextEditingController();
  final FAutocompleteController _keyAutocompleteController =
      FAutocompleteController();

  TextEditingController get passwordTextController => _passwordTextController;
  FAutocompleteController get keyAutocompleteController =>
      _keyAutocompleteController;

  String get password => _passwordTextController.text;
  set password(String value) => _passwordTextController.text = value;

  String get key => _keyAutocompleteController.text;
  set key(String value) => _keyAutocompleteController.text = value;

  new({
    required this.id,
    required this.type,
    String? initialPassword,
    String? initialKey,
  }) {
    if (initialPassword != null) {
      password = initialPassword;
    }
    if (initialKey != null) {
      key = initialKey;
    }
  }

  void dispose() {
    _keyAutocompleteController.dispose();
    _passwordTextController.dispose();
  }
}

class CreateOrEditCredentialsForm extends StatefulHookConsumerWidget {
  final List<DbId>? current;
  final DbId vaultId;
  final bool isEdit;

  const new create({super.key, required this.vaultId})
    : current = null,
      isEdit = false;

  const new edit(this.current, {super.key, required this.vaultId})
    : isEdit = true;

  @override
  ConsumerState<CreateOrEditCredentialsForm> createState() =>
      CreateOrEditCredentialsFormState();
}

class CreateOrEditCredentialsFormState
    extends ConsumerState<CreateOrEditCredentialsForm> {
  late final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final ValueNotifier<List<_CredentialData>> _selectedCredentials;

  @override
  void initState() {
    super.initState();
    _selectedCredentials = ValueNotifier<List<_CredentialData>>([]);
  }

  /// Saves the current state of the form.
  /// Validates the form and creates or updates credentials as necessary.
  /// Returns a list of created credential IDs, or null if validation fails.
  Future<List<DbId>?> save() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return null;
    }

    final credentialService = ref.read(credentialServiceProvider);

    final createdIds = <DbId>[];
    final modifiedIds = <DbId>[];
    for (final data in _selectedCredentials.value) {
      final controllerData = switch (data.type) {
        .key => AutocompleteUtils.fromAutocompleteString(data.key).$1!,
        .password => data.password,
      };

      if (data.id != null) {
        modifiedIds.add(
          await credentialService.update(
            data.id!,
            vaultId: widget.vaultId,
            type: data.type,
            data: controllerData,
          ),
        );
      } else {
        createdIds.add(
          await credentialService.createCredential(
            vaultId: widget.vaultId,
            type: data.type,
            data: controllerData,
          ),
        );
      }
    }

    // check for removed/deleted credentials (in edit mode)
    if (widget.isEdit && widget.current != null) {
      final remaining = widget.current!
          .where((id) => ![...createdIds, ...modifiedIds].contains(id))
          .toList();
      if (remaining.isNotEmpty) {
        await credentialService.deleteByIds(remaining);
      }
    }

    return createdIds;
  }

  @override
  void dispose() {
    for (final credential in _selectedCredentials.value) {
      credential.dispose();
    }
    _selectedCredentials.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final popoverController = useFPopoverController();
    final keyIds = ref.watch(keyIdProvider);
    final keysFuture = useMemoizedFuture(() async {
      return await ref.read(keyServiceProvider).findByIds(keyIds.entities);
    }, [keyIds]);

    useEffect(() {
      if (widget.current != null) {
        ref.read(credentialServiceProvider).findByIds(widget.current!).then((
          creds,
        ) {
          _selectedCredentials.value = creds.map((c) {
            return _CredentialData(
              id: c.id,
              type: c.type,
              initialPassword: c.password,
              initialKey: c.type == CredentialType.key
                  ? AutocompleteUtils.toAutocompleteString(
                      c.key!.id,
                      c.key!.label,
                    )
                  : null,
            );
          }).toList();
        });
      }
      return null;
    }, []);

    return Form(
      key: _formKey,
      child: ValueListenableBuilder(
        valueListenable: _selectedCredentials,
        builder: (_, selectedCredentials, _) {
          buildCredentialLabel(_CredentialData credential) {
            final allowedType = _AllowedCredentialType.values.firstWhere(
              (e) => e.type == credential.type,
            );

            return Text(allowedType.getDisplayName(context));
          }

          buildFormFields() {
            final children = [];

            for (int i = 0; i < selectedCredentials.length; i++) {
              final data = selectedCredentials[i];
              final allowedType = _AllowedCredentialType.values.firstWhere(
                (e) => e.type == data.type,
              );
              children.add(
                Row(
                  spacing: 8,
                  crossAxisAlignment: .end,
                  children: [
                    Expanded(
                      child: switch (allowedType) {
                        .password => FTextFormField.password(
                          control: .managed(
                            controller: data.passwordTextController,
                          ),
                          label: buildCredentialLabel(data),
                          minLines: 1,
                          validator: (s) => Validators.nonEmpty(context, s),
                          autovalidateMode: .onUserInteraction,
                        ),
                        .key => FAutocomplete.textBuilder(
                          control: .managed(
                            controller: data.keyAutocompleteController,
                          ),
                          filter: (query) async {
                            return keysFuture.on(
                              onLoading: () => [],
                              onData: (keys) {
                                final values = keys.map(
                                  (k) => AutocompleteUtils.toAutocompleteString(
                                    k.id,
                                    k.label,
                                  ),
                                );
                                if (query.isEmpty) {
                                  return values;
                                }
                                return values.where(
                                  (v) => v.toLowerCase().contains(
                                    query.toLowerCase(),
                                  ),
                                );
                              },
                            );
                          },
                          contentEmptyBuilder: (_, _) => GestureDetector(
                            onTap: () async {
                              final result = await Commons.showResponsiveSheet(
                                (_) => CreateOrEditKeySheet.create(
                                  initialLabel: data.key.isEmpty
                                      ? null
                                      : data.key.trim(),
                                ),
                              );
                              if (result != null) {
                                final newText =
                                    AutocompleteUtils.toAutocompleteString(
                                      result.$1,
                                      result.$2,
                                    );
                                data.key = newText;
                              }
                            },
                            child: Padding(
                              padding: const .symmetric(
                                horizontal: 8,
                                vertical: 14,
                              ),
                              child: Row(
                                spacing: 4,
                                mainAxisAlignment: .center,
                                children: [
                                  Icon(
                                    LucideIcons.plus,
                                    size: 16,
                                    color: context.theme.colors.foreground,
                                  ),
                                  data.key.isEmpty
                                      ? Text(
                                          'forms.credentials.create_key'.tr(),
                                        )
                                      : const Text(
                                          'forms.credentials.create_key_named',
                                        ).tr(args: [data.key]),
                                ],
                              ),
                            ),
                          ),
                          contentBuilder: (context, text, suggestions) => [
                            for (final suggestion in suggestions)
                              FAutocompleteItem(
                                prefix: const Icon(LucideIcons.keyRound),
                                title: Text(
                                  AutocompleteUtils.fromAutocompleteString(
                                        suggestion,
                                      ).$2 ??
                                      suggestion,
                                ),
                                value: suggestion,
                              ),
                          ],
                          label: buildCredentialLabel(data),
                          minLines: 1,
                          validator: (s) {
                            final empty = Validators.nonEmpty(context, s);
                            if (empty != null) {
                              return empty;
                            }
                            final (
                              id,
                              label,
                            ) = AutocompleteUtils.fromAutocompleteString(
                              s ?? '',
                            );
                            if (id == null ||
                                (keysFuture.hasData &&
                                    !keysFuture.data!.any((k) => k.id == id))) {
                              return 'forms.credentials.error_invalid_key'.tr();
                            }
                            return null;
                          },
                          autovalidateMode: .onUserInteraction,
                        ),
                      },
                    ),
                    FButton.icon(
                      variant: .destructive,
                      onPress: () {
                        final updated = [...selectedCredentials]..removeAt(i);
                        _selectedCredentials.value = updated;
                      },
                      child: const Icon(LucideIcons.trash, size: 16),
                    ),
                  ],
                ),
              );
            }

            return children;
          }

          return Column(
            spacing: 16,
            children: [
              ...buildFormFields(),

              // check if there are any allowed credential types left to add
              if (_AllowedCredentialType.values.any(
                (a) =>
                    !a.singleInstance ||
                    !selectedCredentials.any((e) => e.type == a.type),
              ))
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    FPopoverMenu(
                      arrow: .childCenter,
                      control: .managed(controller: popoverController),
                      menu: [
                        FItemGroup(
                          children: [
                            for (final allowed in _AllowedCredentialType.values)
                              if (!allowed.singleInstance ||
                                  !selectedCredentials.any(
                                    (e) => e.type == allowed.type,
                                  ))
                                FItem(
                                  prefix: Icon(allowed.icon),
                                  title: Text(allowed.getDisplayName(context)),
                                  onPress: () async {
                                    await popoverController.hide();
                                    final updated = [
                                      ...selectedCredentials,
                                      _CredentialData(
                                        id: null,
                                        type: allowed.type,
                                      ),
                                    ];
                                    _selectedCredentials.value = updated;
                                  },
                                ),
                          ],
                        ),
                      ],
                      builder: (context, controller, child) {
                        return FButton(
                          variant: .ghost,
                          prefix: const Icon(LucideIcons.plus),
                          onPress: controller.toggle,
                          child: Flexible(
                            child: Text('forms.credentials.add_auth'.tr()),
                          ),
                        );
                      },
                    ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}
