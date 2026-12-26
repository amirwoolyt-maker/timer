import { DatabaseSync } from 'node:sqlite';
import { readdirSync, readFileSync } from 'node:fs';
import { resolve } from 'node:path';

class MockD1PreparedStatement {
  private bindings: unknown[] = [];

  constructor(
    private readonly db: DatabaseSync,
    private readonly sql: string,
  ) {}

  bind(...values: unknown[]): MockD1PreparedStatement {
    const stmt = new MockD1PreparedStatement(this.db, this.sql);
    stmt.bindings = values;
    return stmt;
  }

  async first<T = Record<string, unknown>>(colName?: string): Promise<T | null> {
    const prepared = this.db.prepare(this.sql);
    const row = prepared.get(...(this.bindings as never[])) as
      | Record<string, unknown>
      | undefined;
    if (!row) return null;
    if (colName) {
      return (row[colName] as T) ?? null;
    }
    return { ...row } as T;
  }

  async all<T = Record<string, unknown>>(): Promise<{
    results: T[];
    success: boolean;
    meta: Record<string, unknown>;
  }> {
    const prepared = this.db.prepare(this.sql);
    const rows = prepared.all(...(this.bindings as never[])) as Record<
      string,
      unknown
    >[];
    return {
      results: rows.map((r) => ({ ...r }) as T),
      success: true,
      meta: {},
    };
  }

  async run(): Promise<{
    results: unknown[];
    success: boolean;
    meta: Record<string, unknown>;
  }> {
    const prepared = this.db.prepare(this.sql);
    const info = prepared.run(...(this.bindings as never[]));
    return {
      results: [],
      success: true,
      meta: {
        changes: info.changes,
        last_row_id: Number(info.lastInsertRowid ?? 0),
      },
    };
  }
}

export class MockD1Database {
  public readonly db: DatabaseSync;

  constructor(applyMigrations = true) {
    this.db = new DatabaseSync(':memory:');
    if (applyMigrations) {
      const migrationsDir = resolve(process.cwd(), 'migrations');
      const files = readdirSync(migrationsDir)
        .filter((f) => f.endsWith('.sql'))
        .sort();
      for (const file of files) {
        const migrationSql = readFileSync(resolve(migrationsDir, file), 'utf-8');
        this.db.exec(migrationSql);
      }
    }
  }

  prepare(sql: string): MockD1PreparedStatement {
    return new MockD1PreparedStatement(this.db, sql);
  }

  async batch(statements: MockD1PreparedStatement[]): Promise<unknown[]> {
    const out: unknown[] = [];
    this.db.exec('BEGIN');
    try {
      for (const stmt of statements) {
        out.push(await stmt.run());
      }
      this.db.exec('COMMIT');
    } catch (err) {
      this.db.exec('ROLLBACK');
      throw err;
    }
    return out;
  }

  async exec(sql: string): Promise<{ count: number; duration: number }> {
    this.db.exec(sql);
    return { count: 1, duration: 0 };
  }
}
