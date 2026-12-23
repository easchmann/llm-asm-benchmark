/*
 * lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each t in 0..q-1:
 *   idx[t] = smallest i in 0..n such that i == n or sorted[i] >= keys[t]
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Scalar binary search per query (classic "first element not less than key"
 * over the half-open index interval [lo, hi)).
 *
 * Leaf function: touches only caller-saved registers (rax, rcx, rdx, rsi,
 * rdi, r8-r11), so no stack frame, no push/pop, plain ret.
 *
 * Relies on the contract guarantees n >= 1 and q >= 1, which make the
 * do-while loop bodies execute at least once; no entry tests are needed.
 *
 * Register allocation:
 *   rdi = n               (unchanged; re-copied into hi each query)
 *   rsi = sorted base     (unchanged; probes use base+index*8 addressing)
 *   rdx = keys_end = keys + 8*q   (converted once on entry)
 *   rcx = running key pointer     (+8 per query)
 *   r8  = running output pointer  (+8 per query)
 *   rax = current key k
 *   r9  = lo
 *   r10 = hi
 *   r11 = mid
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        /* rdx: q -> keys_end = keys + 8*q (base + index*scale) */
        lea     (%rcx, %rdx, 8), %rdx

.Louter:
        mov     (%rcx), %rax            /* k = *keys                       */
        xor     %r9d, %r9d              /* lo = 0 (32-bit xor clears r9)   */
        mov     %rdi, %r10              /* hi = n                          */

        /* Inner loop.  On entry lo=0 < hi=n>=1, so do-while is valid.
         * Invariant: every index < lo holds a value < k,
         *            every index >= hi holds a value >= k (or hi == n).
         * Each iteration strictly shrinks hi-lo, and mid < hi <= n,
         * so the probe never reads sorted[n].                          */
        .p2align 4
.Linner:
        lea     (%r9, %r10), %r11       /* mid = lo + hi (<= 2n, no wrap)  */
        shr     %r11                    /* mid >>= 1 (logical: non-neg)    */
        cmp     %rax, (%rsi, %r11, 8)   /* flags = sorted[mid] - k (signed)*/
        jl      .Lsetlo                 /* sorted[mid] < k -> lo = mid + 1 */
        mov     %r11, %r10              /* sorted[mid] >= k -> hi = mid    */
.Lbottom:
        cmp     %r10, %r9               /* lo - hi                         */
        jb      .Linner                 /* repeat while lo < hi            */

        /* lo == hi == the least qualifying index */
        mov     %r9, (%r8)              /* *idx = lo                       */
        add     $8, %rcx                /* advance key pointer             */
        add     $8, %r8                 /* advance output pointer          */
        cmp     %rdx, %rcx              /* keys ptr - keys_end             */
        jb      .Louter                 /* repeat while more queries       */
        ret

.Lsetlo:
        lea     1(%r11), %r9            /* lo = mid + 1                    */
        jmp     .Lbottom

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
