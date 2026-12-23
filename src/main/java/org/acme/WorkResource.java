package org.acme;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.ArrayList;
import java.util.List;

import jakarta.ws.rs.GET;
import jakarta.ws.rs.Path;

/**
 * Generates activity so the JVM metrics have something to measure.
 */
@Path("/")
public class WorkResource {

    static volatile Object sink;

    private final HttpClient client = HttpClient.newHttpClient();

    @GET
    @Path("ping")
    public String ping() {
        return "pong";
    }

    @GET
    @Path("work")
    public String work() throws Exception {
        // Allocation: small objects (TLAB) and large arrays (outside TLAB) -> jvm.memory.*, jvm.memory.allocation
        List<Object> garbage = new ArrayList<>();
        for (int i = 0; i < 20_000; i++) {
            garbage.add(new byte[128]);
        }
        for (int i = 0; i < 8; i++) {
            garbage.add(new byte[4 << 20]);
        }
        sink = garbage;

        // Garbage collection -> jvm.gc.duration, jvm.memory.used_after_last_gc
        System.gc();

        // Monitor wait -> jvm.cpu.longlock
        Object lock = new Object();
        synchronized (lock) {
            lock.wait(100);
        }

        // Socket read/write -> jvm.network.io, jvm.network.time
        client.send(HttpRequest.newBuilder(URI.create("http://localhost:8080/ping")).build(),
                HttpResponse.BodyHandlers.ofString());

        return "ok\n";
    }
}
