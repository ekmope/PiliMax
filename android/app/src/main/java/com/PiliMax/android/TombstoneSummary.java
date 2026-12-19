package com.PiliMax.android;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

/** AOSP debuggerd/proto/tombstone.proto. Read only the crashing thread.
 * No registers, command line, fault addresses, full paths or memory dumps. */
final class TombstoneSummary {
    private static final int LIMIT = 4 * 1024 * 1024;
    private final byte[] bytes;
    private int pos;
    private final int end;

    private TombstoneSummary(byte[] bytes, int pos, int end) {
        this.bytes = bytes;
        this.pos = pos;
        this.end = end;
    }

    static String read(InputStream stream, int pid) throws java.io.IOException {
        if (stream == null) return "Native trace unavailable from Android";
        ByteArrayOutputStream data = new ByteArrayOutputStream();
        byte[] chunk = new byte[8192];
        int n;
        while ((n = stream.read(chunk)) > 0) {
            if (data.size() + n > LIMIT) return "Native trace exceeds 4 MiB limit";
            data.write(chunk, 0, n);
        }
        if (data.size() == 0) return "Empty native trace";
        TombstoneSummary root = new TombstoneSummary(data.toByteArray(), 0, data.size());
        if (root.number(5) != pid) return "Native trace PID mismatch";
        long tid = root.number(6);
        if (tid <= 0) return "Native trace missing faulting TID";
        StringBuilder out = new StringBuilder("tid=").append(tid);
        TombstoneSummary signal = root.message(10);
        if (signal != null) {
            out.append(" signal=").append(signal.number(1)).append(" ").append(signal.text(2))
               .append(" signalCode=").append(signal.number(3, Long.MIN_VALUE) == Long.MIN_VALUE ? "unknown" : String.valueOf((int)signal.number(3))).append(" ").append(signal.text(4));
        }
        for (TombstoneSummary entry : root.fields(16, 2048)) {
            if (entry.number(1) != tid) continue;
            TombstoneSummary thread = entry.message(2);
            if (thread == null) break;
            out.append(" thread=").append(thread.text(2));
            int index = 0;
            for (TombstoneSummary frame : thread.fields(4, 33)) {
                if (index == 32) { out.append("\n[frames truncated]"); break; }
                out.append("\n#").append(index++).append(" pc ")
                   .append(Long.toHexString(frame.number(1))).append(" ")
                   .append(frame.text(6)).append(" ").append(frame.text(4))
                   .append(" BuildId=").append(frame.text(8));
            }
            if (index == 0) out.append("\nNo native frames supplied");
            return out.toString();
        }
        return out.append("\nFaulting thread unavailable").toString();
    }

    private long varint() {
        long result = 0;
        for (int shift = 0; shift < 64 && pos < end; shift += 7) {
            int b = bytes[pos++] & 255;
            if (shift == 63 && b > 1) break;
            result |= (long)(b & 127) << shift;
            if (b < 128) return result;
        }
        throw new IllegalArgumentException();
    }

    private List<TombstoneSummary> fields(int field, int limit) {
        List<TombstoneSummary> found = new ArrayList<>();
        int cursor = pos;
        while (cursor < end && found.size() < limit) {
            TombstoneSummary input = new TombstoneSummary(bytes, cursor, end);
            long key = input.varint();
            int wire = (int)(key & 7);
            if (wire == 0) {
                input.varint();
            } else {
                long length = wire == 2 ? input.varint() : wire == 1 ? 8 : wire == 5 ? 4 : -1;
                if (length < 0 || length > end - input.pos) throw new IllegalArgumentException();
                if (wire == 2 && key >>> 3 == field) {
                    found.add(new TombstoneSummary(bytes, input.pos, input.pos + (int)length));
                }
                input.pos += (int)length;
            }
            cursor = input.pos;
        }
        return found;
    }

    private long number(int field) { return number(field, 0); }

    private long number(int field, long missing) {
        TombstoneSummary input = new TombstoneSummary(bytes, pos, end);
        while (input.pos < end) {
            long key = input.varint();
            int wire = (int)(key & 7);
            if (wire == 0) {
                long value = input.varint();
                if (key >>> 3 == field) return value;
            } else {
                long length = wire == 2 ? input.varint() : wire == 1 ? 8 : wire == 5 ? 4 : -1;
                if (length < 0 || length > end - input.pos) throw new IllegalArgumentException();
                input.pos += (int)length;
            }
        }
        return missing;
    }

    private TombstoneSummary message(int field) {
        List<TombstoneSummary> result = fields(field, 1);
        return result.isEmpty() ? null : result.get(0);
    }

    private String text(int field) {
        TombstoneSummary part = message(field);
        if (part == null || part.end - part.pos > 1024) return "?";
        String value = new String(bytes, part.pos, part.end - part.pos, StandardCharsets.UTF_8);
        value = value.substring(value.lastIndexOf('/') + 1).replaceAll("[^a-zA-Z0-9_.:+() -]", "_");
        return value.substring(0, Math.min(128, value.length()));
    }
}
