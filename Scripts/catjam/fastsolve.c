/* ねこのおでかけの A*（catjam.solve と同じ規則・同じ見積もり）を C で速く回す。大きい盤（9×9・10×10）の
 * 候補を掘る climb.py が ctypes で呼ぶ。最短手数だけを返す（手順は返さない）。
 *
 *   cc -O2 -shared -fPIC -o Scripts/catjam/fastsolve.so Scripts/catjam/fastsolve.c
 *
 * 状態は猫ごとの置き場所 1 バイト（外は 255）と、頭打ちの手数 1 バイト。 */
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define GONE 255
#define UNREACHABLE 1000
#define MAXCATS 40

static int W, H, N, KEYLEN, CAP;
static const unsigned char *BLOCKED;
static const int *HORIZ, *LEN, *COAT, *WAKE, *DIST;
static int NDOORS;
static const int *DSIDE, *DOFF, *DWID, *DCOAT;

/* ---- 状態の表（開番地法） ---- */
static unsigned char *keys;   /* node ごとの鍵 */
static int *gcost;            /* node ごとの手数 */
static int nodes, capnodes;
static int *table;            /* 鍵 → node（-1 は空き） */
static unsigned char *closedf;
static size_t tablesize;

static uint64_t hashkey(const unsigned char *k) {
    uint64_t h = 1469598103934665603ULL;
    for (int i = 0; i < KEYLEN; i++) { h ^= k[i]; h *= 1099511628211ULL; }
    return h;
}

static void grow_table(void);

static int find_or_add(const unsigned char *k, int *created) {
    if ((size_t)nodes * 2 >= tablesize) grow_table();
    size_t i = hashkey(k) & (tablesize - 1);
    while (table[i] >= 0) {
        if (memcmp(keys + (size_t)table[i] * KEYLEN, k, KEYLEN) == 0) { *created = 0; return table[i]; }
        i = (i + 1) & (tablesize - 1);
    }
    if (nodes >= capnodes) {
        capnodes *= 2;
        keys = realloc(keys, (size_t)capnodes * KEYLEN);
        gcost = realloc(gcost, (size_t)capnodes * sizeof(int));
        closedf = realloc(closedf, (size_t)capnodes);
    }
    memcpy(keys + (size_t)nodes * KEYLEN, k, KEYLEN);
    closedf[nodes] = 0;
    table[i] = nodes;
    *created = 1;
    return nodes++;
}

static void grow_table(void) {
    size_t old = tablesize;
    int *oldt = table;
    tablesize = old ? old * 2 : (1 << 16);
    table = malloc(tablesize * sizeof(int));
    memset(table, -1, tablesize * sizeof(int));
    for (size_t j = 0; j < old; j++) {
        int n = oldt[j];
        if (n < 0) continue;
        size_t i = hashkey(keys + (size_t)n * KEYLEN) & (tablesize - 1);
        while (table[i] >= 0) i = (i + 1) & (tablesize - 1);
        table[i] = n;
    }
    free(oldt);
}

/* ---- 二分ヒープ ---- */
typedef struct { int64_t pri; int node; } Item;
static Item *heap;
static int hsize, hcap;

static void hpush(int64_t pri, int node) {
    if (hsize >= hcap) { hcap = hcap ? hcap * 2 : 1 << 16; heap = realloc(heap, (size_t)hcap * sizeof(Item)); }
    int c = hsize++;
    heap[c].pri = pri; heap[c].node = node;
    while (c > 0) {
        int p = (c - 1) / 2;
        if (heap[c].pri >= heap[p].pri) break;
        Item t = heap[c]; heap[c] = heap[p]; heap[p] = t; c = p;
    }
}

static int hpop(void) {
    if (!hsize) return -1;
    int top = heap[0].node;
    heap[0] = heap[--hsize];
    int p = 0;
    for (;;) {
        int l = 2 * p + 1, r = l + 1, s = p;
        if (l < hsize && heap[l].pri < heap[s].pri) s = l;
        if (r < hsize && heap[r].pri < heap[s].pri) s = r;
        if (s == p) break;
        Item t = heap[p]; heap[p] = heap[s]; heap[s] = t; p = s;
    }
    return top;
}

/* ---- 規則 ---- */
static const int DR[4] = {-1, 1, 0, 0}, DC[4] = {0, 0, -1, 1}; /* up down left right */

static int occ_cell(const int *grid, int cat, int r, int c) {
    if (r < 0 || c < 0 || r >= H || c >= W) return 1;
    int x = r * W + c;
    return BLOCKED[x] || (grid[x] >= 0 && grid[x] != cat);
}

static int reach(const int *grid, int cat, int pos, int side) {
    int r = pos / W, c = pos % W;
    int rows = (LEN[cat] == 1 || HORIZ[cat]) ? 1 : 2;
    int cols = (LEN[cat] == 2 && HORIZ[cat]) ? 2 : 1;
    int steps = 0;
    for (;;) {
        int nr = r + DR[side] * (steps + 1), nc = c + DC[side] * (steps + 1);
        if (occ_cell(grid, cat, nr, nc)) return steps;
        if (rows == 2 && occ_cell(grid, cat, nr + 1, nc)) return steps;
        if (cols == 2 && occ_cell(grid, cat, nr, nc + 1)) return steps;
        steps++;
    }
}

static int can_exit(int cat, int stop, int side) {
    int r = stop / W, c = stop % W;
    int rows = (LEN[cat] == 1 || HORIZ[cat]) ? 1 : 2;
    int cols = (LEN[cat] == 2 && HORIZ[cat]) ? 2 : 1;
    int at, low, span;
    switch (side) {
    case 0: at = r == 0; low = c; span = cols; break;
    case 1: at = r + rows - 1 == H - 1; low = c; span = cols; break;
    case 2: at = c == 0; low = r; span = rows; break;
    default: at = c + cols - 1 == W - 1; low = r; span = rows; break;
    }
    if (!at) return 0;
    for (int d = 0; d < NDOORS; d++)
        if (DSIDE[d] == side && DOFF[d] <= low && low + span <= DOFF[d] + DWID[d] && DCOAT[d] == COAT[cat]) return 1;
    return 0;
}

static int estimate(const unsigned char *k) {
    int t = 0;
    for (int i = 0; i < N; i++) if (k[i] != GONE) t += DIST[i * W * H + k[i]];
    return t;
}

/* 最短手数。解けなければ -1、調べた状態が limit を超えたら -2。 */
int cj_solve(int w, int h, const unsigned char *blocked, int ncats, const int *horiz, const int *len,
             const int *coat, const int *wake, int ndoors, const int *dside, const int *doff, const int *dwid,
             const int *dcoat, const int *dist, const int *start, int turn, int cap, int limit) {
    W = w; H = h; N = ncats; KEYLEN = ncats + 1; CAP = cap; BLOCKED = blocked;
    HORIZ = horiz; LEN = len; COAT = coat; WAKE = wake; DIST = dist;
    NDOORS = ndoors; DSIDE = dside; DOFF = doff; DWID = dwid; DCOAT = dcoat;
    if (ncats > MAXCATS || w * h >= GONE) return -3;
    nodes = 0; capnodes = 1 << 16; hsize = 0; tablesize = 0; table = NULL;
    keys = malloc((size_t)capnodes * KEYLEN); gcost = malloc((size_t)capnodes * sizeof(int));
    closedf = malloc((size_t)capnodes);
    grow_table();
    unsigned char k[MAXCATS + 1], child[MAXCATS + 1];
    for (int i = 0; i < N; i++) k[i] = start[i] < 0 ? GONE : (unsigned char)start[i];
    k[N] = (unsigned char)(turn < cap ? turn : cap);
    int created, result = -1, closedcount = 0;
    int h0 = estimate(k);
    if (h0 >= UNREACHABLE) goto done;
    int n0 = find_or_add(k, &created);
    gcost[n0] = turn;
    hpush((int64_t)(turn + h0) * 64 + (63 - (turn < 63 ? turn : 63)), n0);
    int *grid = malloc(sizeof(int) * W * H);
    for (;;) {
        int node = hpop();
        if (node < 0) break;
        if (closedf[node]) continue;
        closedf[node] = 1;
        closedcount++;
        memcpy(k, keys + (size_t)node * KEYLEN, KEYLEN);
        int g = gcost[node];
        int done_all = 1;
        for (int i = 0; i < N; i++) if (k[i] != GONE) { done_all = 0; break; }
        if (done_all) { result = g - turn; break; }
        if (closedcount > limit) { result = -2; break; }
        for (int x = 0; x < W * H; x++) grid[x] = -1;
        for (int i = 0; i < N; i++) {
            if (k[i] == GONE) continue;
            grid[k[i]] = i;
            if (LEN[i] == 2) grid[k[i] + (HORIZ[i] ? 1 : W)] = i;
        }
        for (int cat = 0; cat < N; cat++) {
            if (k[cat] == GONE || g < WAKE[cat]) continue;
            int pos = k[cat];
            for (int side = 0; side < 4; side++) {
                int steps = reach(grid, cat, pos, side);
                int stride = DR[side] * W + DC[side];
                int nexits = can_exit(cat, pos + stride * steps, side);
                for (int s = 1; s <= steps + nexits; s++) {
                    memcpy(child, k, KEYLEN);
                    child[cat] = s <= steps ? (unsigned char)(pos + stride * s) : GONE;
                    child[N] = (unsigned char)(g + 1 < cap ? g + 1 : cap);
                    int hh = estimate(child);
                    if (hh >= UNREACHABLE) continue;
                    int cn = find_or_add(child, &created);
                    if (!created && (closedf[cn] || gcost[cn] <= g + 1)) continue;
                    gcost[cn] = g + 1;
                    hpush((int64_t)(g + 1 + hh) * 64 + (63 - (g + 1 < 63 ? g + 1 : 63)), cn);
                }
            }
        }
    }
    free(grid);
done:
    free(keys); free(gcost); free(closedf); free(table); free(heap);
    heap = NULL; hcap = 0;
    return result;
}
