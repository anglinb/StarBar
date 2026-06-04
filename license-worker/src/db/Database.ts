import { Data, Effect, Layer } from "effect"

export class DatabaseError extends Data.TaggedError("DatabaseError")<{
  readonly cause: unknown
  readonly message: string
}> {}

export interface DatabaseClient {
  readonly first: <A>(sql: string, params?: readonly unknown[]) => Effect.Effect<A | null, DatabaseError>
  readonly all: <A>(sql: string, params?: readonly unknown[]) => Effect.Effect<readonly A[], DatabaseError>
  readonly run: (sql: string, params?: readonly unknown[]) => Effect.Effect<D1Result, DatabaseError>
}

export const makeDatabase = (binding: D1Database): DatabaseClient => {
  const prepare = (sql: string, params: readonly unknown[] = []) => binding.prepare(sql).bind(...params)

  const capture = (cause: unknown) =>
    new DatabaseError({
      cause,
      message: cause instanceof Error ? cause.message : String(cause),
    })

  return {
    first: <A>(sql: string, params: readonly unknown[] = []) =>
      Effect.tryPromise({
        try: () => prepare(sql, params).first<A>(),
        catch: capture,
      }),

    all: <A>(sql: string, params: readonly unknown[] = []) =>
      Effect.tryPromise({
        try: async () => {
          const result = await prepare(sql, params).all<A>()
          return result.results ?? []
        },
        catch: capture,
      }),

    run: (sql: string, params: readonly unknown[] = []) =>
      Effect.tryPromise({
        try: () => prepare(sql, params).run(),
        catch: capture,
      }),
  }
}

export class Database extends Effect.Service<Database>()("Database", {
  effect: Effect.sync(
    (): DatabaseClient => ({
      first: () => Effect.dieMessage("Database must be provided from a Cloudflare D1 binding."),
      all: () => Effect.dieMessage("Database must be provided from a Cloudflare D1 binding."),
      run: () => Effect.dieMessage("Database must be provided from a Cloudflare D1 binding."),
    })
  ),
}) {
  static layer(binding: D1Database) {
    return Layer.succeed(Database, Database.make(makeDatabase(binding)))
  }
}
