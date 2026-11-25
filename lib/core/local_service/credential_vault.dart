import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

abstract interface class CredentialVault {
  String? read(String key);
  void write(String key, String secret);
  void delete(String key);
  factory CredentialVault.system() => Platform.isWindows
      ? WindowsCredentialVault()
      : Platform.isMacOS
      ? MacCredentialVault()
      : throw UnsupportedError('credential_vault_unavailable');
}

final class _Credential extends Struct {
  @Uint32()
  external int flags;
  @Uint32()
  external int type;
  external Pointer<Utf16> target;
  external Pointer<Utf16> comment;
  @Uint64()
  external int lastWritten;
  @Uint32()
  external int blobSize;
  external Pointer<Uint8> blob;
  @Uint32()
  external int persist;
  @Uint32()
  external int attributeCount;
  external Pointer<Void> attributes;
  external Pointer<Utf16> alias;
  external Pointer<Utf16> username;
}

final class WindowsCredentialVault implements CredentialVault {
  final _library = DynamicLibrary.open('advapi32.dll');
  final _lastError = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<Uint32 Function(), int Function()>('GetLastError');
  @override
  String? read(String key) {
    final name = key.toNativeUtf16();
    final result = calloc<Pointer<_Credential>>();
    try {
      final call = _library
          .lookupFunction<
            Int32 Function(
              Pointer<Utf16>,
              Uint32,
              Uint32,
              Pointer<Pointer<_Credential>>,
            ),
            int Function(
              Pointer<Utf16>,
              int,
              int,
              Pointer<Pointer<_Credential>>,
            )
          >('CredReadW');
      if (call(name, 1, 0, result) == 0) {
        final error = _lastError();
        if (error == 1168) return null;
        throw StateError('credential_read_failed');
      }
      try {
        return utf8.decode(
          result.value.ref.blob.asTypedList(result.value.ref.blobSize),
        );
      } finally {
        _library.lookupFunction<
          Void Function(Pointer<Void>),
          void Function(Pointer<Void>)
        >('CredFree')(result.value.cast());
      }
    } finally {
      calloc.free(name);
      calloc.free(result);
    }
  }

  @override
  void write(String key, String secret) {
    final record = calloc<_Credential>();
    final target = key.toNativeUtf16();
    final user = 'Fly local service'.toNativeUtf16();
    final bytes = utf8.encode(secret);
    final blob = calloc<Uint8>(bytes.length)
      ..asTypedList(bytes.length).setAll(0, bytes);
    try {
      record.ref
        ..type = 1
        ..target = target
        ..username = user
        ..blob = blob
        ..blobSize = bytes.length
        ..persist = 2;
      final call = _library
          .lookupFunction<
            Int32 Function(Pointer<_Credential>, Uint32),
            int Function(Pointer<_Credential>, int)
          >('CredWriteW');
      if (call(record, 0) == 0) throw StateError('credential_write_failed');
    } finally {
      blob.asTypedList(bytes.length).fillRange(0, bytes.length, 0);
      calloc.free(blob);
      calloc.free(target);
      calloc.free(user);
      calloc.free(record);
    }
  }

  @override
  void delete(String key) {
    final name = key.toNativeUtf16();
    try {
      if (_library.lookupFunction<
                Int32 Function(Pointer<Utf16>, Uint32, Uint32),
                int Function(Pointer<Utf16>, int, int)
              >('CredDeleteW')(name, 1, 0) ==
              0 &&
          read(key) != null) {
        throw StateError('credential_delete_failed');
      }
    } finally {
      calloc.free(name);
    }
  }
}

/// Keychain generic passwords; secrets never appear in process arguments/files.
/// The implementation must still be signed and verified on a real macOS host.
final class MacCredentialVault implements CredentialVault {
  final _security = DynamicLibrary.open(
    '/System/Library/Frameworks/Security.framework/Security',
  );
  final _cf = DynamicLibrary.open(
    '/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation',
  );
  Pointer<Void> _constant(DynamicLibrary library, String name) =>
      library.lookup<Pointer<Void>>(name).value;
  void _release(Pointer<Void> value) =>
      _cf.lookupFunction<
        Void Function(Pointer<Void>),
        void Function(Pointer<Void>)
      >('CFRelease')(value);
  Pointer<Void> _string(String value) {
    final text = value.toNativeUtf8();
    try {
      return _cf.lookupFunction<
        Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Uint32),
        Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, int)
      >('CFStringCreateWithCString')(nullptr, text, 0x08000100);
    } finally {
      calloc.free(text);
    }
  }

  Pointer<Void> _dictionary(Map<Pointer<Void>, Pointer<Void>> values) {
    final dict =
        _cf.lookupFunction<
          Pointer<Void> Function(
            Pointer<Void>,
            IntPtr,
            Pointer<Void>,
            Pointer<Void>,
          ),
          Pointer<Void> Function(
            Pointer<Void>,
            int,
            Pointer<Void>,
            Pointer<Void>,
          )
        >('CFDictionaryCreateMutable')(
          nullptr,
          0,
          _cf.lookup<Void>('kCFTypeDictionaryKeyCallBacks'),
          _cf.lookup<Void>('kCFTypeDictionaryValueCallBacks'),
        );
    final set = _cf
        .lookupFunction<
          Void Function(Pointer<Void>, Pointer<Void>, Pointer<Void>),
          void Function(Pointer<Void>, Pointer<Void>, Pointer<Void>)
        >('CFDictionarySetValue');
    values.forEach((key, value) => set(dict, key, value));
    return dict;
  }

  Pointer<Void> _query(String key, {bool result = false}) {
    final service = _string('com.flyproduct.local-service');
    final account = _string(key);
    try {
      return _dictionary({
        _constant(_security, 'kSecClass'): _constant(
          _security,
          'kSecClassGenericPassword',
        ),
        _constant(_security, 'kSecAttrService'): service,
        _constant(_security, 'kSecAttrAccount'): account,
        if (result)
          _constant(_security, 'kSecReturnData'): _constant(
            _cf,
            'kCFBooleanTrue',
          ),
      });
    } finally {
      _release(service);
      _release(account);
    }
  }

  @override
  String? read(String key) {
    final query = _query(key, result: true);
    final result = calloc<Pointer<Void>>();
    try {
      final status = _security
          .lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Pointer<Void>>),
            int Function(Pointer<Void>, Pointer<Pointer<Void>>)
          >('SecItemCopyMatching')(query, result);
      if (status == -25300) return null;
      if (status != 0) throw StateError('credential_read_failed');
      try {
        final size = _cf
            .lookupFunction<
              IntPtr Function(Pointer<Void>),
              int Function(Pointer<Void>)
            >('CFDataGetLength')(result.value);
        final bytes = _cf
            .lookupFunction<
              Pointer<Uint8> Function(Pointer<Void>),
              Pointer<Uint8> Function(Pointer<Void>)
            >('CFDataGetBytePtr')(result.value);
        return utf8.decode(bytes.asTypedList(size));
      } finally {
        _release(result.value);
      }
    } finally {
      _release(query);
      calloc.free(result);
    }
  }

  @override
  void write(String key, String secret) {
    final query = _query(key);
    final bytes = utf8.encode(secret);
    final dataBytes = calloc<Uint8>(bytes.length)
      ..asTypedList(bytes.length).setAll(0, bytes);
    final data = _cf
        .lookupFunction<
          Pointer<Void> Function(Pointer<Void>, Pointer<Uint8>, IntPtr),
          Pointer<Void> Function(Pointer<Void>, Pointer<Uint8>, int)
        >('CFDataCreate')(nullptr, dataBytes, bytes.length);
    final attributes = _dictionary({
      _constant(_security, 'kSecValueData'): data,
    });
    try {
      var status = _security
          .lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Void>),
            int Function(Pointer<Void>, Pointer<Void>)
          >('SecItemUpdate')(query, attributes);
      if (status == -25300) {
        _cf.lookupFunction<
          Void Function(Pointer<Void>, Pointer<Void>, Pointer<Void>),
          void Function(Pointer<Void>, Pointer<Void>, Pointer<Void>)
        >('CFDictionarySetValue')(
          query,
          _constant(_security, 'kSecValueData'),
          data,
        );
        status = _security
            .lookupFunction<
              Int32 Function(Pointer<Void>, Pointer<Pointer<Void>>),
              int Function(Pointer<Void>, Pointer<Pointer<Void>>)
            >('SecItemAdd')(query, nullptr);
      }
      if (status != 0) throw StateError('credential_write_failed');
    } finally {
      dataBytes.asTypedList(bytes.length).fillRange(0, bytes.length, 0);
      calloc.free(dataBytes);
      _release(data);
      _release(attributes);
      _release(query);
    }
  }

  @override
  void delete(String key) {
    final query = _query(key);
    try {
      final status = _security
          .lookupFunction<
            Int32 Function(Pointer<Void>),
            int Function(Pointer<Void>)
          >('SecItemDelete')(query);
      if (status != 0 && status != -25300) {
        throw StateError('credential_delete_failed');
      }
    } finally {
      _release(query);
    }
  }
}
