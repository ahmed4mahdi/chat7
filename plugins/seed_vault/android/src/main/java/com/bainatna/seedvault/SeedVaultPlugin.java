package com.bainatna.seedvault;

import androidx.annotation.NonNull;

import com.google.android.gms.auth.blockstore.Blockstore;
import com.google.android.gms.auth.blockstore.BlockstoreClient;
import com.google.android.gms.auth.blockstore.RetrieveBytesRequest;
import com.google.android.gms.auth.blockstore.RetrieveBytesResponse;
import com.google.android.gms.auth.blockstore.StoreBytesData;

import java.nio.charset.StandardCharsets;
import java.util.Collections;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

public class SeedVaultPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
    private MethodChannel channel;
    private BlockstoreClient client;

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
        client = Blockstore.getClient(binding.getApplicationContext());
        channel = new MethodChannel(binding.getBinaryMessenger(), "bainatna/seedvault");
        channel.setMethodCallHandler(this);
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        String key = call.argument("key");
        if (call.method.equals("save")) {
            String value = call.argument("value");
            // Cloud backup only when it is end-to-end encrypted (screen lock set)
            client.isEndToEndEncryptionAvailable()
                    .addOnSuccessListener(e2e -> store(key, value, e2e, result))
                    .addOnFailureListener(e -> store(key, value, false, result));
        } else if (call.method.equals("read")) {
            RetrieveBytesRequest request = new RetrieveBytesRequest.Builder()
                    .setKeys(Collections.singletonList(key))
                    .build();
            client.retrieveBytes(request)
                    .addOnSuccessListener(response -> {
                        RetrieveBytesResponse.BlockstoreData data = response.getBlockstoreDataMap().get(key);
                        result.success(data == null ? null : new String(data.getBytes(), StandardCharsets.UTF_8));
                    })
                    .addOnFailureListener(e -> result.error("read", e.getMessage(), null));
        } else {
            result.notImplemented();
        }
    }

    private void store(String key, String value, boolean cloud, MethodChannel.Result result) {
        StoreBytesData data = new StoreBytesData.Builder()
                .setKey(key)
                .setBytes(value.getBytes(StandardCharsets.UTF_8))
                .setShouldBackupToCloud(cloud)
                .build();
        client.storeBytes(data)
                .addOnSuccessListener(n -> result.success(cloud))
                .addOnFailureListener(e -> result.error("save", e.getMessage(), null));
    }
}
