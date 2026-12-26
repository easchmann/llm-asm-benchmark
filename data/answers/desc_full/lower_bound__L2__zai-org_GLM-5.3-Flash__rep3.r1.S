/* lower_bound.S
 *
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * idx[t] = min { i in [0,n] : i == n || sorted[i] >= keys[t] }
 *
 * Strategy: branchless binary search, vectorized over 4 queries at a
 * time with AVX2 (vpgatherqq).
 *
 * Loop invariant: answer in [lo, lo+len]   (with lo+len == n kept).
 *   half = len/2; probe = lo + half - 1     (0 <= probe <= n-2, in bounds)
 *   if (sorted[probe] < key) lo += half;    len -= half (lane independent)
 * Ends with len == 1, lo == n-1; then
 *   answer = lo + (sorted[lo] < key).
 *
 * IMPORTANT (the bug fixed here): for AVX2 gather instructions the
 * MASK register is destroyed -- every lane that gets gathered has its
 * mask element set to zero after the load (this is what allows the
 * documented fault-retry loop).  The mask must therefore be rebuilt
 * with vpcmpeqq immediately before *every* gather, otherwise the
 * second and later gathers load nothing and the search compares stale
 * data.  Also, the search loops are now "while (len > 1)" loops with
 * the test at the top, so n == 1 never probes with index -1.
 *
 * Remaining 1..3 queries are handled with the same branchless scalar
 * search.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function

/*  rdi = n        rsi = sorted     rdx = q
    rcx = keys     r8  = idx                                     */
lower_bound:
    push    %r12
    push    %r13

    mov     %rdx, %r10                  /* r10 = queries remaining */

    .p2align 4
.vec_loop:                              /* full blocks of 4 queries */
    cmp     $4, %r10
    jb      .tail

    vmovdqu (%rcx), %ymm1               /* ymm1 = keys[t..t+3] */
    vpxor   %ymm0, %ymm0, %ymm0         /* ymm0 = lo = 0 */
    mov     %rdi, %r9                   /* r9  = len = n */

    .p2align 4
.search:
    cmp     $1, %r9
    jbe     .sfin                       /* while (len > 1) */
    mov     %r9, %rax
    shr     $1, %rax                    /* rax = half = len >> 1 */
    lea     -1(%rax), %r11              /* r11 = half - 1 */
    movq    %r11, %xmm6
    vpbroadcastq %xmm6, %ymm6
    vpaddq  %ymm6, %ymm0, %ymm7         /* ymm7 = probe = lo + half - 1 */

    /* mask register is zeroed by each gather: rebuild it every time */
    vpcmpeqq %ymm5, %ymm5, %ymm5
    vpgatherqq %ymm5, (%rsi,%ymm7,8), %ymm2   /* ymm2 = sorted[probe] */

    vpcmpgtq %ymm2, %ymm1, %ymm3        /* ymm3 = (sorted[probe] < key) */

    movq    %rax, %xmm6
    vpbroadcastq %xmm6, %ymm6           /* broadcast half */
    vpand   %ymm6, %ymm3, %ymm4
    vpaddq  %ymm4, %ymm0, %ymm0         /* lo += mask ? half : 0 */

    sub     %rax, %r9                   /* len -= half (lane independent) */
    jmp     .search

    .p2align 4
.sfin:                                  /* len == 1, lo == n-1 */
    /* answer = lo + (sorted[lo] < key) */
    vpcmpeqq %ymm5, %ymm5, %ymm5
    vpgatherqq %ymm5, (%rsi,%ymm0,8), %ymm2   /* ymm2 = sorted[lo] */
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpsrlq  $63, %ymm3, %ymm3           /* all-ones (-1) -> 1 */
    vpaddq  %ymm3, %ymm0, %ymm0

    vmovdqu %ymm0, (%r8)                /* store 4 results */

    add     $32, %rcx
    add     $32, %r8
    sub     $4, %r10
    jmp     .vec_loop

    .p2align 4
.tail:                                  /* leftover 1..3 queries, scalar */
    test    %r10, %r10
    je      .done

    mov     (%rcx), %r11                /* r11 = key */
    xor     %edx, %edx                  /* rdx = lo = 0 */
    mov     %rdi, %r9                   /* r9  = len = n */

    .p2align 4
.tsearch:
    cmp     $1, %r9
    jbe     .tfin                       /* while (len > 1) */
    mov     %r9, %rax
    shr     $1, %rax                    /* rax = half */
    lea     -1(%rax), %r12              /* probe index = lo + half - 1 */
    add     %rdx, %r12
    mov     (%rsi,%r12,8), %r13         /* r13 = sorted[probe] */
    cmp     %r11, %r13
    jge     .tskip                      /* sorted[probe] >= key: stay */
    add     %rax, %rdx                  /* lo += half */
.tskip:
    sub     %rax, %r9                   /* len -= half */
    jmp     .tsearch

    .p2align 4
.tfin:
    mov     (%rsi,%rdx,8), %r13         /* r13 = sorted[lo] */
    cmp     %r11, %r13
    jge     .tnoadd                     /* sorted[lo] >= key: idx = lo */
    inc     %rdx                        /* else idx = lo + 1 */
.tnoadd:
    mov     %rdx, (%r8)

    add     $8, %rcx
    add     $8, %r8
    dec     %r10
    jnz     .tail

.done:
    vzeroupper
    pop     %r13
    pop     %r12
    ret

    .size   lower_bound, .-lower_bound
