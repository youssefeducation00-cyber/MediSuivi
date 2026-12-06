package com.example.medsuiviv1;

import java.io.*;
import java.nio.file.*;
import java.security.*;
import java.util.Properties;

/** Bounded-memory, verified extraction. No partial model is ever loaded. */
public final class ChunkModel {
    public interface Assets { InputStream open(String name) throws IOException; }
    private static String hex(byte[] data) {
        StringBuilder s = new StringBuilder();
        for (byte b : data) s.append(String.format("%02x", b & 255));
        return s.toString();
    }
    public static void install(File dir, Properties p, Assets assets) throws Exception {
        long size = Long.parseLong(p.getProperty("size"));
        int parts = Integer.parseInt(p.getProperty("parts"));
        String sha = p.getProperty("sha256", "");
        if (size < 4 || parts < 1 || parts > 32 || !sha.matches("[0-9a-f]{64}"))
            throw new IOException("Description du modèle invalide.");
        if (!dir.isDirectory() && !dir.mkdirs()) throw new IOException("Stockage inaccessible.");
        File target = new File(dir, "model.gguf"), stamp = new File(dir, "verified.sha256");
        File temp = new File(dir, "model.part");
        Files.deleteIfExists(temp.toPath());
        if (target.length() == size && stamp.isFile()
                && new String(Files.readAllBytes(stamp.toPath()), java.nio.charset.StandardCharsets.UTF_8).trim().equals(sha)) return;
        if (dir.getUsableSpace() < size + 128L * 1024 * 1024)
            throw new IOException("Espace insuffisant. Libérez au moins " + ((size / 1000000000L) + 1) + " Go puis réessayez.");
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        long total = 0;
        byte[] buffer = new byte[1024 * 1024];
        try {
            try (FileOutputStream output = new FileOutputStream(temp)) {
                for (int i = 0; i < parts; i++) {
                    long expected = Long.parseLong(p.getProperty("part." + i + ".size"));
                    if (expected <= 0 || expected > 512L * 1024 * 1024 || expected > size - total)
                        throw new IOException("Taille de fragment invalide.");
                    long copied = 0;
                    try (InputStream input = assets.open(String.format(java.util.Locale.ROOT, "part-%03d.mgpart", i))) {
                        int n;
                        while ((n = input.read(buffer)) != -1) {
                            if (Thread.currentThread().isInterrupted()) throw new InterruptedIOException();
                            copied += n;
                            if (copied > expected) throw new IOException("Fragment trop grand.");
                            output.write(buffer, 0, n); digest.update(buffer, 0, n);
                        }
                    }
                    if (copied != expected) throw new IOException("Fragment incomplet.");
                    total += copied;
                }
                output.getFD().sync();
            }
            if (total != size || !hex(digest.digest()).equals(sha))
                throw new IOException("Modèle incomplet ou corrompu. Réinstallez l’application.");
            try (InputStream in = new FileInputStream(temp)) {
                if (in.read() != 71 || in.read() != 71 || in.read() != 85 || in.read() != 70)
                    throw new IOException("Le modèle intégré n’est pas un GGUF.");
            }
            Files.move(temp.toPath(), target.toPath(), StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE);
            Files.write(stamp.toPath(), sha.getBytes(java.nio.charset.StandardCharsets.UTF_8));
        } finally { Files.deleteIfExists(temp.toPath()); }
    }
}
