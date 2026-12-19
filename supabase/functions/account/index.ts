import {
  DeleteObjectCommand,
  GetObjectCommand,
  HeadObjectCommand,
  PutObjectCommand,
  S3Client,
} from "npm:@aws-sdk/client-s3@3";
import { getSignedUrl } from "npm:@aws-sdk/s3-request-presigner@3";
import { createClient } from "npm:@supabase/supabase-js@2";

const maxPhotoBytes = 4 * 1024 * 1024;
const avatarBucket = "pokam-avatars";
const cors = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, apikey, content-type, x-client-info",
  "access-control-allow-methods": "POST, OPTIONS",
  "cache-control": "no-store",
};

function json(body: unknown, status = 200) {
  return Response.json(body, { status, headers: cors });
}

function tigrisConfig() {
  const accessKeyId = Deno.env.get("TIGRIS_ACCESS_KEY_ID");
  const secretAccessKey = Deno.env.get("TIGRIS_SECRET_ACCESS_KEY");
  const bucket = Deno.env.get("TIGRIS_BUCKET");
  return accessKeyId && secretAccessKey && bucket && accessKeyId !== secretAccessKey
    ? { accessKeyId, secretAccessKey, bucket } : undefined;
}

function tigrisStorage() {
  const config = tigrisConfig();
  if (!config) throw new Error("Tigris storage configuration is incomplete.");
  const { accessKeyId, secretAccessKey, bucket } = config;
  const s3 = new S3Client({
    endpoint: "https://t3.storage.dev",
    region: "auto",
    forcePathStyle: true,
    requestChecksumCalculation: "WHEN_REQUIRED",
    responseChecksumValidation: "WHEN_REQUIRED",
    credentials: { accessKeyId, secretAccessKey },
  });
  return { s3, bucket };
}

function imageType(bytes: Uint8Array) {
  const magic = (offset: number, ...values: number[]) =>
    values.every((byte, index) => bytes[offset + index] === byte);
  if (magic(0, 0xff, 0xd8, 0xff)) return "image/jpeg";
  if (magic(0, 137, 80, 78, 71, 13, 10, 26, 10)) return "image/png";
  if (magic(0, 82, 73, 70, 70) && magic(8, 87, 69, 66, 80)) return "image/webp";
  return undefined;
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return new Response(null, { headers: cors });
  if (request.method !== "POST") return json({ error: "Method not allowed." }, 405);
  const jwt = request.headers.get("Authorization")?.match(/^Bearer (\S+)$/i)?.[1];
  if (!jwt) return json({ error: "Sign in first." }, 401);
  const admin = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false, autoRefreshToken: false } },
  );
  const { data: { user }, error } = await admin.auth.getUser(jwt);
  if (error || !user) return json({ error: "Sign in again." }, 401);

  // Stop reading before an oversized JSON body is buffered.
  const reader = request.body?.getReader();
  if (!reader) return json({ error: "Missing body." }, 400);
  const decoder = new TextDecoder();
  let raw = "";
  let received = 0;
  let body: { action?: string; photo?: string };
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      received += value.byteLength;
      if (received > Math.ceil(maxPhotoBytes / 3) * 4 + 256) {
        await reader.cancel();
        return json({ error: "Choose a photo under 4 MB." }, 413);
      }
      raw += decoder.decode(value, { stream: true });
    }
    body = JSON.parse(raw + decoder.decode());
    if (!body || typeof body !== "object") return json({ error: "Invalid body." }, 400);
  } catch {
    return json({ error: "Invalid request." }, 400);
  }

  const key = `profiles/${user.id}/avatar`;
  const avatars = admin.storage.from(avatarBucket);
  const savedProvider = user.app_metadata.pokam_photo_provider as "tigris" | "supabase" | undefined;
  const storageProvider = savedProvider ?? (tigrisConfig() ? "tigris" : "supabase");

  async function removePhoto(provider: typeof savedProvider) {
    if (provider === "tigris") {
      const { s3, bucket } = tigrisStorage();
      await s3.send(new DeleteObjectCommand({ Bucket: bucket, Key: key }));
    } else if (provider === "supabase") {
      const { error: removeError } = await avatars.remove([key]);
      if (removeError) throw removeError;
    }
  }
  try {
    if (body.action === "photo") {
      if (user.app_metadata.pokam_erasing === true) {
        return json({ error: "Account deletion is in progress." }, 409);
      }
      if (typeof body.photo !== "string") return json({ error: "Missing photo." }, 400);
      let bytes: Uint8Array;
      try {
        bytes = Uint8Array.from(atob(body.photo), (char) => char.charCodeAt(0));
      } catch {
        return json({ error: "Invalid photo." }, 400);
      }
      if (bytes.length > maxPhotoBytes) return json({ error: "Choose a photo under 4 MB." }, 413);
      const contentType = imageType(bytes);
      if (!contentType) return json({ error: "Use a JPEG, PNG or WebP photo." }, 415);
      if (!savedProvider) {
        const { error: providerError } = await admin.auth.admin.updateUserById(user.id, {
          app_metadata: { pokam_photo_provider: storageProvider },
        });
        if (providerError) throw providerError;
      }
      if (storageProvider === "tigris") {
        const { s3, bucket } = tigrisStorage();
        await s3.send(new PutObjectCommand({
          Bucket: bucket, Key: key, ContentType: contentType, Body: bytes,
          CacheControl: "private, max-age=60",
        }));
      } else {
        const { error: uploadError } = await avatars.upload(key, bytes, {
          upsert: true, contentType, cacheControl: "60",
        });
        if (uploadError) throw uploadError;
      }
      const { data: latest, error: accountCheck } = await admin.auth.admin.getUserById(user.id);
      if (accountCheck?.status === 404 || latest?.user?.app_metadata.pokam_erasing === true) {
        await removePhoto(storageProvider);
        return json({ error: "Account was deleted." }, 401);
      }
      return json({ ok: true });
    }
    if (body.action === "photo_url") {
      if (!savedProvider) return json({ url: null });
      if (savedProvider === "supabase") {
        const { data: urlData, error: urlError } = await avatars.createSignedUrl(key, 900);
        if (urlError) {
          if (urlError.message.toLowerCase().includes("not found")) return json({ url: null });
          throw urlError;
        }
        return json({ url: urlData.signedUrl });
      }
      const { s3, bucket } = tigrisStorage();
      try {
        await s3.send(new HeadObjectCommand({ Bucket: bucket, Key: key }));
      } catch (failure) {
        if ((failure as { $metadata?: { httpStatusCode?: number } }).$metadata?.httpStatusCode === 404) {
          return json({ url: null });
        }
        throw failure;
      }
      const url = await getSignedUrl(s3, new GetObjectCommand({ Bucket: bucket, Key: key }), { expiresIn: 900 });
      return json({ url });
    }
    if (body.action === "erase") {
      // Retriable if the object is already absent. Preserve the account if storage deletion fails.
      const { data: marked, error: markError } = await admin.auth.admin.updateUserById(user.id, {
        app_metadata: { pokam_erasing: true },
      });
      if (markError) throw markError;
      const provider = marked.user?.app_metadata.pokam_photo_provider as typeof savedProvider;
      await removePhoto(provider);
      const { error: deletionError } = await admin.auth.admin.deleteUser(user.id);
      if (deletionError) throw deletionError;
      return json({ ok: true });
    }
    return json({ error: "Unknown account action." }, 400);
  } catch (failure) {
    console.error("Account operation failed", failure instanceof Error ? failure.name : "UnknownError");
    return json({ error: "Account service is temporarily unavailable." }, 503);
  }
});
