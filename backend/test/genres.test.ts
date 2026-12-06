// Genres (any sport) and app builds from before them (src/util.ts).
//
// Builds without the X-Setlist-Client header only ever see Runs, and their
// saves can't erase a stored Genre. Builds with it see everything.

import { env } from "cloudflare:workers";
import { describe, expect, it } from "vitest";
import { call, callJson, newRunner, type Runner } from "./helpers";

const NEW = { "X-Setlist-Client": "2" };
const T1 = "2026-12-01T10:00:00.000Z";
const T2 = "2026-12-02T10:00:00.000Z";
const T3 = "2026-12-03T10:00:00.000Z";

function rid(name: string): string {
  return `${name}-${crypto.randomUUID().slice(0, 8)}`;
}

function show(id: string, extra: Record<string, unknown> = {}) {
  return {
    schemaVersion: 1,
    id,
    date: "2026-12-01T07:30:00.000",
    venue: "live",
    workoutType: "easy",
    distanceMiles: 3.1,
    durationSeconds: 1800,
    effort: 5,
    feel: "good",
    createdAt: T1,
    updatedAt: T1,
    deletedAt: null,
    ...extra,
  };
}

async function push(
  r: Runner,
  table: string,
  rows: { id: string; data: Record<string, unknown>; updatedAt: string }[],
  headers: Record<string, string> = {},
) {
  const res = await callJson("POST", `/api/sync/${table}`, {
    token: r.token,
    headers,
    body: { rows: rows.map((x) => ({ ...x, deletedAt: null })) },
  });
  expect(res.status).toBe(200);
}

async function pullIds(r: Runner, table: string, headers: Record<string, string> = {}) {
  const res = await callJson("GET", `/api/sync/${table}`, { token: r.token, headers });
  expect(res.status).toBe(200);
  return (res.body.rows as any[]).map((x) => x.id).sort();
}

async function stored(id: string, kind = "shows") {
  const row = await env.DB.prepare("SELECT data FROM records WHERE kind = ? AND id = ?")
    .bind(kind, id)
    .first<{ data: string }>();
  return JSON.parse(row!.data);
}

async function profile(r: Runner, stageName: string) {
  const res = await callJson("PUT", "/api/crew/profile", {
    token: r.token,
    body: { stageName, color: 1 },
  });
  expect(res.status).toBe(200);
}

async function crewPair() {
  const maya = await newRunner("Maya");
  const ryan = await newRunner("Ryan");
  await profile(maya, "Maya");
  await profile(ryan, "Ryan");
  const code = (await callJson("POST", "/api/crew/invite", { token: maya.token })).body.code;
  expect((await call("POST", "/api/crew/join", { token: ryan.token, body: { code } })).status).toBe(200);
  return { maya, ryan };
}

describe("sync with Genres", () => {
  it("older builds pull Runs only; Genre builds pull everything", async () => {
    const r = await newRunner();
    const oldRun = rid("old-run");
    const run = rid("run");
    const ride = rid("ride");
    const swim = rid("swim");
    await push(r, "shows", [
      { id: oldRun, data: show(oldRun), updatedAt: T1 },
      { id: run, data: show(run, { sport: "run", schemaVersion: 2 }), updatedAt: T1 },
      { id: ride, data: show(ride, { sport: "ride", schemaVersion: 2 }), updatedAt: T1 },
      { id: swim, data: show(swim, { sport: "swim", schemaVersion: 2 }), updatedAt: T1 },
    ], NEW);
    expect(await pullIds(r, "shows")).toEqual([oldRun, run].sort());
    expect(await pullIds(r, "shows", NEW)).toEqual([oldRun, run, ride, swim].sort());
  });

  it("a bad or old header counts as an older build", async () => {
    const r = await newRunner();
    const ride = rid("ride");
    await push(r, "shows", [{ id: ride, data: show(ride, { sport: "ride" }), updatedAt: T1 }], NEW);
    expect(await pullIds(r, "shows", { "X-Setlist-Client": "1" })).toEqual([]);
    expect(await pullIds(r, "shows", { "X-Setlist-Client": "two" })).toEqual([]);
    expect(await pullIds(r, "shows", { "X-Setlist-Client": "3" })).toEqual([ride]);
  });

  it("older builds don't get non-running Tours or Saved Mixes; Gear always syncs", async () => {
    const r = await newRunner();
    const runTour = rid("tour");
    const rideTour = rid("tour");
    const mix = rid("mix");
    const bike = rid("gear");
    await push(r, "tours", [
      { id: runTour, data: { id: runTour, setup: { raceDate: "2027-04-01" } }, updatedAt: T1 },
      { id: rideTour, data: { id: rideTour, sport: "ride", event: "century", setup: { raceDate: "2027-04-01" } }, updatedAt: T1 },
    ], NEW);
    await push(r, "saved_mixes", [{ id: mix, data: { id: mix, sport: "ride" }, updatedAt: T1 }], NEW);
    await push(r, "gear", [{ id: bike, data: { id: bike, name: "Road bike", sports: ["ride"] }, updatedAt: T1 }], NEW);
    expect(await pullIds(r, "tours")).toEqual([runTour]);
    expect(await pullIds(r, "saved_mixes")).toEqual([]);
    expect(await pullIds(r, "gear")).toEqual([bike]);
    expect(await pullIds(r, "tours", NEW)).toEqual([runTour, rideTour].sort());
  });

  it("an older build's save keeps the stored Genre fields", async () => {
    const r = await newRunner();
    const id = rid("show");
    const extras = { laps: 66, poolLengthYd: 25, stroke: "free" };
    await push(r, "shows", [{
      id,
      data: show(id, { sport: "other", sportName: "Pickleball", extras, schemaVersion: 2 }),
      updatedAt: T1,
    }], NEW);
    // The older build edits the notes and saves the Show as it knows it.
    await push(r, "shows", [{ id, data: show(id, { notes: "Edited on build 6" }), updatedAt: T2 }]);
    const data = await stored(id);
    expect(data.notes).toBe("Edited on build 6");
    expect(data.sport).toBe("other");
    expect(data.sportName).toBe("Pickleball");
    expect(data.extras).toEqual(extras);
  });

  it("an older build's save keeps Gear's Genres", async () => {
    const r = await newRunner();
    const id = rid("gear");
    await push(r, "gear", [{ id, data: { id, name: "Shoes", sports: ["run", "walk"] }, updatedAt: T1 }], NEW);
    await push(r, "gear", [{ id, data: { id, name: "Shoes", retired: true }, updatedAt: T2 }]);
    expect(await stored(id, "gear")).toEqual({ id, name: "Shoes", retired: true, sports: ["run", "walk"] });
  });

  it("an older build's save of a Run stays exactly what it sent", async () => {
    const r = await newRunner();
    const id = rid("show");
    await push(r, "shows", [{ id, data: show(id), updatedAt: T1 }]);
    const edited = show(id, { notes: "Again", crewPrivate: true });
    await push(r, "shows", [{ id, data: edited, updatedAt: T2 }]);
    expect(await stored(id)).toEqual(edited);
  });

  it("a Genre build can change or clear the Genre fields", async () => {
    const r = await newRunner();
    const id = rid("show");
    await push(r, "shows", [{
      id,
      data: show(id, { sport: "other", sportName: "Pickleball" }),
      updatedAt: T1,
    }], NEW);
    await push(r, "shows", [{
      id,
      data: show(id, { sport: "run", sportName: null }),
      updatedAt: T2,
    }], NEW);
    const data = await stored(id);
    expect(data.sport).toBe("run");
    expect(data.sportName).toBeNull();
  });

  it("an older save that's out of date still loses to the stored copy", async () => {
    const r = await newRunner();
    const id = rid("show");
    await push(r, "shows", [{ id, data: show(id, { sport: "ride", notes: "new" }), updatedAt: T3 }], NEW);
    await push(r, "shows", [{ id, data: show(id, { notes: "old" }), updatedAt: T2 }]);
    expect(await stored(id)).toMatchObject({ sport: "ride", notes: "new" });
  });

  it("never rewrites records nobody saved", async () => {
    const r = await newRunner();
    const id = rid("show");
    await push(r, "shows", [{ id, data: show(id), updatedAt: T1 }]);
    const before = await env.DB.prepare("SELECT data, synced_at FROM records WHERE id = ?").bind(id).first();
    await pullIds(r, "shows", NEW);
    await pullIds(r, "shows");
    const after = await env.DB.prepare("SELECT data, synced_at FROM records WHERE id = ?").bind(id).first();
    expect(after).toEqual(before);
  });
});

describe("The Crew with Genres", () => {
  it("older builds see a mate's Runs only, in the feed and on the friend page", async () => {
    const { maya, ryan } = await crewPair();
    const run = rid("run");
    const ride = rid("ride");
    await push(maya, "shows", [
      { id: run, data: show(run), updatedAt: T1 },
      { id: ride, data: show(ride, { sport: "ride", distanceMiles: 40 }), updatedAt: T1 },
    ], NEW);
    const showIds = (posts: any[]) => posts.map((p) => p.showId).sort();

    const oldFeed = await callJson("GET", "/api/crew/feed", { token: ryan.token });
    expect(showIds(oldFeed.body.posts)).toEqual([run]);
    const newFeed = await callJson("GET", "/api/crew/feed", { token: ryan.token, headers: NEW });
    expect(showIds(newFeed.body.posts)).toEqual([run, ride].sort());

    const path = `/api/crew/mates/${maya.user.id}`;
    expect(showIds((await callJson("GET", path, { token: ryan.token })).body.shows)).toEqual([run]);
    expect(
      showIds((await callJson("GET", path, { token: ryan.token, headers: NEW })).body.shows),
    ).toEqual([run, ride].sort());
  });

  it("older builds don't see a mate's non-running Tour; Genre builds get its Genre", async () => {
    const { maya, ryan } = await crewPair();
    const id = rid("tour");
    const raceDate = new Date(Date.now() + 60 * 86400_000).toISOString().slice(0, 10);
    await push(maya, "tours", [{
      id,
      data: { id, name: "Century Tour", sport: "ride", event: "century", setup: { raceDate } },
      updatedAt: T1,
    }], NEW);
    const mateOf = (body: any) => body.mates.find((m: any) => m.userId === maya.user.id);

    const old = await callJson("GET", "/api/crew/mates", { token: ryan.token });
    expect(mateOf(old.body).tour).toBeNull();
    const fresh = await callJson("GET", "/api/crew/mates", { token: ryan.token, headers: NEW });
    expect(mateOf(fresh.body).tour).toMatchObject({ id, sport: "ride", event: "century" });

    const detail = await callJson("GET", `/api/crew/mates/${maya.user.id}`, { token: ryan.token });
    expect(detail.body.tour).toBeNull();
  });

  it("Tour invites to a non-running Tour reach Genre builds only", async () => {
    const { maya, ryan } = await crewPair();
    const id = rid("tour");
    const raceDate = new Date(Date.now() + 60 * 86400_000).toISOString().slice(0, 10);
    await push(maya, "tours", [{
      id,
      data: { id, name: "Swim Tour", sport: "swim", event: "mile", setup: { raceDate } },
      updatedAt: T1,
    }], NEW);
    const sent = await callJson("POST", "/api/crew/tour-invites", {
      token: maya.token,
      headers: NEW,
      body: { tourId: id, to: [ryan.user.id] },
    });
    expect(sent.status).toBe(200);
    const old = await callJson("GET", "/api/crew/tour-invites", { token: ryan.token });
    expect(old.body.invites).toEqual([]);
    const fresh = await callJson("GET", "/api/crew/tour-invites", { token: ryan.token, headers: NEW });
    expect(fresh.body.invites).toHaveLength(1);
    expect(fresh.body.invites[0]).toMatchObject({ tourId: id, sport: "swim", event: "mile" });
  });
});
