// Writes and reads `.cacao` files with the same libraries and settings as Android's
// BackupCodec.kt and PinHasher.kt, so the iOS tests can prove both platforms read each other.
// Run through backup-fixtures.sh.
//
//   java -cp bcprov.jar BackupFixture.java hash <pin>
//   java -cp bcprov.jar BackupFixture.java pack <cacao.db> <out.cacao> [password]
//   java -cp bcprov.jar BackupFixture.java unpack <in.cacao> <out.db> [password]

import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.security.SecureRandom;
import java.util.*;
import java.util.regex.*;
import java.util.zip.*;
import javax.crypto.Cipher;
import javax.crypto.spec.*;
import org.bouncycastle.crypto.generators.Argon2BytesGenerator;
import org.bouncycastle.crypto.params.Argon2Parameters;

public class BackupFixture {
    static final Base64.Encoder B64 = Base64.getEncoder().withoutPadding();

    public static void main(String[] a) throws Exception {
        String password = a.length > 3 ? a[3] : null;
        switch (a[0]) {
            case "hash" -> {
                byte[] salt = random(16);
                System.out.println("$argon2id$v=19$m=19456,t=2,p=1$" + B64.encodeToString(salt) + "$"
                    + B64.encodeToString(derive(a[1], salt, 19456, 2)));
            }
            case "pack" -> pack(Path.of(a[1]), Path.of(a[2]), password);
            case "unpack" -> unpack(Path.of(a[1]), Path.of(a[2]), password);
            default -> throw new IllegalArgumentException(a[0]);
        }
    }

    static void pack(Path db, Path out, String password) throws Exception {
        byte[] payload = Files.readAllBytes(db);
        String kdf = "null";
        if (password != null) {
            byte[] salt = random(16), nonce = random(12);
            payload = cipher(Cipher.ENCRYPT_MODE, password, salt, 19456, 2, nonce).doFinal(payload);
            kdf = "{\"salt\":\"" + B64.encodeToString(salt) + "\",\"memoryKib\":19456,\"iterations\":2,\"parallelism\":1,\"nonce\":\""
                + B64.encodeToString(nonce) + "\"}";
        }
        String manifest = "{\"formatVersion\":1,\"schemaVersion\":3,\"appVersion\":\"0.1.4\",\"platform\":\"android\","
            + "\"createdAt\":\"2026-12-23T00:00:00Z\",\"encrypted\":" + (password != null) + ",\"kdf\":" + kdf + "}";
        try (ZipOutputStream zip = new ZipOutputStream(Files.newOutputStream(out))) {
            zip.putNextEntry(new ZipEntry("manifest.json"));
            zip.write(manifest.getBytes(StandardCharsets.UTF_8));
            zip.closeEntry();
            zip.putNextEntry(new ZipEntry(password == null ? "cacao.db" : "cacao.db.enc"));
            zip.write(payload);
            zip.closeEntry();
        }
    }

    static void unpack(Path in, Path out, String password) throws Exception {
        Map<String, byte[]> files = new HashMap<>();
        try (ZipInputStream zip = new ZipInputStream(Files.newInputStream(in))) {
            for (ZipEntry e; (e = zip.getNextEntry()) != null; ) files.put(e.getName(), zip.readAllBytes());
        }
        String manifest = new String(files.get("manifest.json"), StandardCharsets.UTF_8);
        byte[] db = files.get("cacao.db");
        if (password != null) {
            Base64.Decoder d = Base64.getDecoder();
            db = cipher(Cipher.DECRYPT_MODE, password, d.decode(field(manifest, "salt")),
                Integer.parseInt(field(manifest, "memoryKib")), Integer.parseInt(field(manifest, "iterations")),
                d.decode(field(manifest, "nonce"))).doFinal(files.get("cacao.db.enc"));
        }
        Files.write(out, db);
    }

    static String field(String json, String name) {
        Matcher m = Pattern.compile("\"" + name + "\":\"?([^\",}]+)").matcher(json);
        if (!m.find()) throw new IllegalStateException("missing " + name);
        return m.group(1).replace("\\/", "/");
    }

    static Cipher cipher(int mode, String password, byte[] salt, int memory, int iterations, byte[] nonce) throws Exception {
        Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
        c.init(mode, new SecretKeySpec(derive(password, salt, memory, iterations), "AES"), new GCMParameterSpec(128, nonce));
        return c;
    }

    static byte[] derive(String secret, byte[] salt, int memory, int iterations) {
        Argon2BytesGenerator g = new Argon2BytesGenerator();
        g.init(new Argon2Parameters.Builder(Argon2Parameters.ARGON2_id).withVersion(Argon2Parameters.ARGON2_VERSION_13)
            .withMemoryAsKB(memory).withIterations(iterations).withParallelism(1).withSalt(salt).build());
        byte[] out = new byte[32];
        g.generateBytes(secret.getBytes(StandardCharsets.UTF_8), out);
        return out;
    }

    static byte[] random(int n) {
        byte[] b = new byte[n];
        new SecureRandom().nextBytes(b);
        return b;
    }
}
