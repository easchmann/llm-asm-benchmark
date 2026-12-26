/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each query t in [0, q):
 *   idx[t] = min { i in [0, n] : i == n || sorted[i] >= keys[t] }
 *
 * Branchless binary search, 4 queries in parallel with AVX2 vpgatherqq,
 * scalar tail for the last q & 3 queries.  GNU as, AT&T syntax, SysV.
 *
 * Note on vpblendvb (AT&T): operands are
 *     vpblendvb %mask, %src_set_if_mask_bit_1, %src_if_zero, %dest
 */

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14

    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
    mov    %rsi, %rbx              /* rbx = sorted base */
    mov    %rcx, %r12              /* r12 = running keys pointer */
    mov    %r8,  %r13              /* r13 = running idx pointer */
    mov    %rdi, %r14              /* r14 = n */

    mov    %rdx, %rsi
    shr    $2,   %rsi              /* rsi = q >> 2 (number of 4-query blocks) */
    mov    %rdx, %rcx
    and    $3,   %rcx              /* rcx = q & 3 (scalar tail count) */

    /* ---- broadcast constants (kept live across the whole function) ---- */
    movq   %r14, %xmm0
    vpbroadcastq %xmm0, %ymm15     /* ymm15 = n */
    lea    -1(%r14), %rax
    movq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm14     /* ymm14 = n - 1 */
    mov    $1, %rax
    movq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm13     /* ymm13 = 1 */

    test   %rsi, %rsi
    je     .Ltail

/* ---------------------------------------------------------------------
 * Vector main loop: one block of 4 queries per iteration.
 *   ymm0 = keys (4 lanes)
 *   ymm1 = lo, ymm2 = hi
 *   ymm3 = lane mask (blend control), ymm4 = mid, ymm5 = gather mask,
 *   ymm6 = gathered sorted[mid], ymm7 = mid + 1
 * --------------------------------------------------------------------- */
.Lblock:
    vmovdqu (%r12), %ymm0          /* load 4 keys */
    vpxor   %ymm1, %ymm1, %ymm1    /* lo = 0 */
    vmovdqa %ymm15, %ymm2          /* hi = n */

.Linner:
    /* convergence: any lane with hi > lo ? */
    vpcmpgtq  %ymm1, %ymm2, %ymm3  /* ymm3 = (hi > lo) signed */
    vpmovmskb %ymm3, %eax
    test      %eax, %eax
    je        .Lstore

    /* mid = lo + ((hi - lo) >> 1) */
    vpsubq    %ymm1, %ymm2, %ymm4  /* hi - lo */
    vpsrlq    $1, %ymm4, %ymm4
    vpaddq    %ymm1, %ymm4, %ymm4  /* mid */

    /* clamp mid to n-1:  mid = (mid > n-1) ? n-1 : mid.
       While a lane is active, mid < n always, so the clamp is a no-op
       there; the clamp only guards converged lanes whose answer is n
       (lo == hi == n), which would otherwise gather sorted[n] out of
       bounds.  Such lanes replay sorted[n-1] ≥ kekey or < key: with
       sorted[n-1] < key they keep lo = n (unchanged) and get hi = n-1,
       so the convergence test sees no lane with hi > lo and the block
       exits with lo = n. */
    vpcmpgtq  %ymm14, %ymm4, %ymm3          /* ymm3 = (mid > n-1) */
    vpblendvb %ymm3, %ymm14, %ymm4, %ymm4   /* mid = min(mid, n-1) */

    /* gather m = sorted[mid]; refill mask each iteration: the gather clears
       the mask bits of lanes it loaded.  All indices are in [0, n-1]. */
    vpcmpeqd  %ymm5, %ymm5, %ymm5  /* all-ones gather mask */
    vpgatherqq %ymm5, (%rbx,%ymm4,8), %ymm6    /* ymm6 = sorted[mid] */

    /* lane predicate: sorted[mid] < key  (signed 64-bit) */
    vpcmpgtq  %ymm6, %ymm0, %ymm3  /* ymm3 = (key > m) = lt mask */

    vpaddq    %ymm13, %ymm4, %ymm7 /* mid + 1 */

    /* lt : lo = mid+1, hi = mid ;  else lo unchanged, hi = mid */
    vpblendvb %ymm3, %ymm7, %ymm1, %ymm1    /* lo = lt ? mid+1 : lo */
    vpblendvb %ymm3, %ymm4, %ymm2, %ymm2    /* hi = lt ? mid   : hi */
    jmp .Linner

.Lstore:
    vmovdqu %ymm1, (%r13)          /* store the 4 answers */
    add     $32, %r12
    add     $32, %r13
    dec     %rsi
    jne     .Lblock

/* ---------------------------------------------------------------------
 * Scalar tail: the last q & 3 queries, one at a time.
 *   rax = key, r9 = lo, r10 = hi, r11 = mid, rdx = scratch
 * --------------------------------------------------------------------- */
.Ltail:
    test   %rcx, %rcx
    je     .Ldone
.Ltailq:
    mov    (%r12), %rax            /* key */
    add    $8, %r12
    xor    %r9d, %r9d              /* lo = 0 */
    mov    %r14, %r10              /* hi = n */
.Lsinner:
    mov    %r10, %r11
    sub    %r9,  %r11
    shr    $1,   %r11
    add    %r9,  %r11              /* mid = lo + ((hi - lo) >> 1) */
    mov    (%rbx,%r11,8), %rdx     /* m = sorted[mid] (mid <= n-1 here) */
    cmp    %rax, %rdx              /* rdx - rax = m - key (signed flags) */
    lea    1(%r11), %rdx
    cmovl  %rdx, %r9               /* m <  key : lo = mid + 1 */
    cmovge %r11, %r10              /* m >= key : hi = mid */
    cmp    %r10, %r9               /* lo < hi ? */
    jl     .Lsinner
    mov    %r9, (%r13)             /* idx[t] = lo */
    add    $8, %r13
    dec    %rcx
    jne    .Ltailq

.Ldone:
    vzeroupper
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size lower_bound, . - lower_bound
