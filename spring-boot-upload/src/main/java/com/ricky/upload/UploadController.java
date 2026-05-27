package com.ricky.upload;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.web.bind.annotation.*;
import software.amazon.awssdk.services.s3.model.PutObjectRequest;
import software.amazon.awssdk.services.s3.presigner.S3Presigner;
import software.amazon.awssdk.services.s3.presigner.model.PresignedPutObjectRequest;
import software.amazon.awssdk.services.s3.presigner.model.PutObjectPresignRequest;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;

/**
 * Endpoints:
 *   GET  /upload/health           -> service ping
 *   POST /upload/presign          -> body {"filename": "..."} returns a pre-signed PUT url
 *   GET  /upload/presign?filename=foo.csv  (convenience)
 *
 * The pre-signed url uploads directly to the raw S3 bucket. Once the object lands,
 * an S3 ObjectCreated event invokes the trigger Lambda which starts the Step Functions
 * pipeline (Glue -> SageMaker).
 */
@RestController
@RequestMapping("/upload")
public class UploadController {

    private static final Logger log = LoggerFactory.getLogger(UploadController.class);

    private final S3Presigner presigner;

    @Value("${app.aws.raw-bucket:${RAW_BUCKET:}}")
    private String rawBucket;

    @Value("${app.upload.url-ttl-seconds:600}")
    private long urlTtlSeconds;

    public UploadController(S3Presigner presigner) {
        this.presigner = presigner;
    }

    @GetMapping("/health")
    public Map<String, Object> health() {
        return Map.of(
                "status", "ok",
                "service", "upload-service",
                "rawBucket", rawBucket,
                "ts", Instant.now().toString()
        );
    }

    @PostMapping("/presign")
    public Map<String, Object> presignPost(@RequestBody PresignRequest body) {
        return presign(body.filename(), body.contentType());
    }

    @GetMapping("/presign")
    public Map<String, Object> presignGet(
            @RequestParam("filename") String filename,
            @RequestParam(value = "contentType", required = false) String contentType) {
        return presign(filename, contentType);
    }

    private Map<String, Object> presign(String filename, String contentType) {
        if (filename == null || filename.isBlank()) {
            throw new IllegalArgumentException("filename is required");
        }
        if (rawBucket == null || rawBucket.isBlank()) {
            throw new IllegalStateException("RAW_BUCKET env var not configured");
        }

        // Namespacing the key avoids collisions if two clients upload the same name
        String safeName = filename.replaceAll("[^A-Za-z0-9._-]", "_");
        String key = "uploads/" + UUID.randomUUID() + "/" + safeName;

        PutObjectRequest.Builder putBuilder = PutObjectRequest.builder()
                .bucket(rawBucket)
                .key(key);
        if (contentType != null && !contentType.isBlank()) {
            putBuilder.contentType(contentType);
        }

        PutObjectPresignRequest presignRequest = PutObjectPresignRequest.builder()
                .signatureDuration(Duration.ofSeconds(urlTtlSeconds))
                .putObjectRequest(putBuilder.build())
                .build();

        PresignedPutObjectRequest presigned = presigner.presignPutObject(presignRequest);
        log.info("Generated pre-signed PUT for s3://{}/{} ttl={}s", rawBucket, key, urlTtlSeconds);

        return Map.of(
                "uploadUrl", presigned.url().toString(),
                "method", "PUT",
                "bucket", rawBucket,
                "key", key,
                "expiresInSeconds", urlTtlSeconds,
                "expiresAt", Instant.now().plusSeconds(urlTtlSeconds).toString()
        );
    }

    public record PresignRequest(String filename, String contentType) {}
}
