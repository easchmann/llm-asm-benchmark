/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * SysV ABI argument registers on entry:
 *   rdi = n
 *   rsi = sorted
 *   rdx = q
 *   rcx = keys
 *   r8  = idx
 *
 * For each key t in [0, q), binary search for the smallest index i in [0, n]
 * such that i == n or sorted[i] >= key, and store it into idx[t].
 *
 * Register plan (all caller-saved, so no save/restore needed):
 *   r9  = n           (fixed)
 *   r10 = sorted ptr  (fixed)
 *   r11 = q           (fixed)
 *   rcx = keys ptr    (fixed, from arg)
 *   r8  = idx ptr     (fixed, from arg)
 *   rax = t (key index, loop counter)
 *   rdx = key value / scratch
 *   rsi = lo
 *   rdi = hi
 *   We need one more scratch register for 'mid' and 'sorted[mid]'.
 *   We can reuse rdi/rsi cleverly, or use xmm/other GPR without needing
 *   save: there is no fully free caller-saved GPR left (rax,rcx,rdx,
 *   rsi,rdi,r8,r9,r10,r11 all used). We'll compute mid in-place using
 *   rdi and a temporary via stack-free arithmetic, reusing rdx after
 *   caching key in... Actually simplest: push/pop one callee-saved reg
 *   is fine too - pushing/popping within the function is allowed and
 *   keeps the ABI contract. We'll just do that for clarity & safety.
 */

    .globl lower_bound
    .text
    .p2align 4
lower_bound:
    pushq   %rbx
    pushq   %r12

    movq    %rdi, %r9         /* n */
    movq    %rsi, %r10        /* sorted */
    movq    %rdx, %r11        /* q */
    /* rcx = keys, r8 = idx already in place */

    testq   %r11, %r11
    jle     .Lret

    xorq    %rax, %rax        /* t = 0 */

.Lkey_loop:
    movq    (%rcx,%rax,8), %rdx   /* key = keys[t] */

    xorq    %rsi, %rsi        /* lo = 0 */
    movq    %r9, %rdi         /* hi = n */

.Lbsearch_loop:
    cmpq    %rdi, %rsi
    jge     .Lbsearch_end

    /* mid = lo + (hi - lo) / 2 */
    movq    %rdi, %rbx
    subq    %rsi, %rbx
    shrq    $1, %rbx
    addq    %rsi, %rbx        /* rbx = mid */

    movq    (%r10,%rbx,8), %r12   /* r12 = sorted[mid] */
    cmpq    %rdx, %r12
    jl      .Lmove_right

    movq    %rbx, %rdi        /* hi = mid */
    jmp     .Lbsearch_loop

.Lmove_right:
    leaq    1(%rbx), %rsi     /* lo = mid + 1 */
    jmp     .Lbsearch_loop

.Lbsearch_end:
    movq    %rsi, (%r8,%rax,8)  /* idx[t] = lo */

    incq    %rax
    cmpq    %r11, %rax
    jl      .Lkey_loop

.Lret:
    popq    %r12
    popq    %rbx
    ret
