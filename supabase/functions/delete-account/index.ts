import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { decodeJwt, importPKCS8, SignJWT } from "jose";

type DeletionRequest = {
  appleAuthorizationCode?: string | null;
};

const appleTokenEndpoint = "https://appleid.apple.com/auth/token";
const appleRevokeEndpoint = "https://appleid.apple.com/auth/revoke";

function requiredEnvironmentValue(name: string): string {
  const value = Deno.env.get(name)?.trim();
  if (!value) throw new Error(`missing_${name.toLowerCase()}`);
  return value;
}

async function appleClientCredentials() {
  const teamID = requiredEnvironmentValue("APPLE_TEAM_ID");
  const keyID = requiredEnvironmentValue("APPLE_KEY_ID");
  const clientID = requiredEnvironmentValue("APPLE_CLIENT_ID");
  const privateKeyPEM = requiredEnvironmentValue("APPLE_PRIVATE_KEY")
    .replaceAll("\\n", "\n");
  const privateKey = await importPKCS8(privateKeyPEM, "ES256");
  const now = Math.floor(Date.now() / 1000);
  const clientSecret = await new SignJWT({})
    .setProtectedHeader({ alg: "ES256", kid: keyID })
    .setIssuer(teamID)
    .setSubject(clientID)
    .setAudience("https://appleid.apple.com")
    .setIssuedAt(now)
    .setExpirationTime(now + 5 * 60)
    .sign(privateKey);
  return { clientID, clientSecret };
}

async function revokeAppleGrant(
  authorizationCode: string,
  expectedSubject: string,
): Promise<void> {
  const { clientID, clientSecret } = await appleClientCredentials();
  const exchangeResponse = await fetch(appleTokenEndpoint, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      client_id: clientID,
      client_secret: clientSecret,
      code: authorizationCode,
      grant_type: "authorization_code",
    }),
  });
  if (!exchangeResponse.ok) {
    throw new Error(`apple_exchange_${exchangeResponse.status}`);
  }

  const exchange = await exchangeResponse.json() as {
    access_token?: string;
    refresh_token?: string;
    id_token?: string;
  };
  if (
    !exchange.id_token || decodeJwt(exchange.id_token).sub !== expectedSubject
  ) {
    throw new Error("apple_identity_mismatch");
  }
  const token = exchange.refresh_token ?? exchange.access_token;
  if (!token) throw new Error("apple_token_missing");

  const revokeResponse = await fetch(appleRevokeEndpoint, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      client_id: clientID,
      client_secret: clientSecret,
      token,
      token_type_hint: exchange.refresh_token
        ? "refresh_token"
        : "access_token",
    }),
  });
  if (!revokeResponse.ok) {
    throw new Error(`apple_revoke_${revokeResponse.status}`);
  }
}

export default {
  fetch: withSupabase({ auth: "user" }, async (request, context) => {
    if (request.method !== "DELETE") {
      return Response.json(
        { error: "method_not_allowed" },
        { status: 405, headers: { Allow: "DELETE" } },
      );
    }

    const userID = context.userClaims?.id;
    if (!userID) {
      return Response.json({ error: "unauthorized" }, { status: 401 });
    }

    const { data: userResult, error: userError } = await context.supabaseAdmin
      .auth.admin.getUserById(userID);
    if (userError || !userResult.user) {
      console.error("Account lookup failed before deletion", {
        userID,
        code: userError?.code,
      });
      return Response.json({ error: "account_lookup_failed" }, { status: 500 });
    }

    const appleIdentity = userResult.user.identities?.find((identity) =>
      identity.provider === "apple"
    );
    if (appleIdentity) {
      let payload: DeletionRequest;
      try {
        payload = await request.json() as DeletionRequest;
      } catch {
        return Response.json({ error: "apple_reauthentication_required" }, {
          status: 400,
        });
      }
      const authorizationCode = payload.appleAuthorizationCode?.trim();
      const appleSubject = appleIdentity.identity_data?.sub;
      if (!authorizationCode || typeof appleSubject !== "string") {
        return Response.json({ error: "apple_reauthentication_required" }, {
          status: 400,
        });
      }
      try {
        await revokeAppleGrant(authorizationCode, appleSubject);
      } catch (error) {
        console.error("Sign in with Apple revocation failed", {
          userID,
          reason: error instanceof Error ? error.message : "unknown",
        });
        return Response.json({ error: "apple_revocation_failed" }, {
          status: 502,
        });
      }
    }

    const { error } = await context.supabaseAdmin.auth.admin.deleteUser(userID);
    if (error) {
      console.error("Account deletion failed", { userID, code: error.code });
      return Response.json({ error: "account_deletion_failed" }, {
        status: 500,
      });
    }

    return Response.json({ deleted: true });
  }),
};
