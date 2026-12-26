/* lower_bound.S
 *
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * Computes, for each query key t:  idx[t] = min { i in [0,n] :
 *          i == n || sorted[i] >= keys[t] }   (classic lower_bound).
 *
 * Strategy: branchless binary search, vectorized over 4 queries at a
 * time with AVX2 (vpgatherqq).  Every iteration of the search loop:
 *      half = len/2
 *      probe = lo + half - 1            (always < n, in bounds)
 *      if (sorted[probe] < key) lo += half
 *      len -= half                      (identical for every lane,
 *                                        so trip counts never diverge)
 * Loop ends with len == 1, at which point the answer is
 *      lo + (sorted[lo] < key).
 * Invariant maintained is lo <= answer <= lo + len, hence lo <= n-1 at
 * the end and every gather stays in bounds.
 *
 * Remaining 1..3 queries (q not a multiple of 4) are done with the same
 * branchless scalar algorithm.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function

/*  rdi = n        rsi = sorted     rdx = q
    rcx = keys     r8  = idx                                     */
lower_bound:
    push    %r12
    push    %r13

    /* all-ones mask used to force every gather lane */
    vpcmpeqq %ymm5, %ymm5, %ymm5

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
    mov     %r9, %rax
    shr     $1, %rax                    /* rax = half = len >> 1 */
    lea     -1(%rax), %r11
    movq    %r11, %xmm6
    vpbroadcastq %xmm6, %ymm6           /* broadcast (half - 1) */
    vpaddq  %ymm6, %ymm0, %ymm7         /* ymm7 = probe = lo + half - 1 */

    vpgatherqq %ymm5, (%rsi,%ymm7,8), %ymm2   /* sorted[probe] */

    vpcmpgtq %ymm2, %ymm1, %ymm3        /* ymm3 = (sorted[probe] < key) */

    movq    %rax, %xmm6
    vpbroadcastq %xmm6, %ymm6           /* broadcast half */
    vpand   %ymm6, %ymm3, %ymm4
    vpaddq  %ymm4, %ymm0, %ymm0         /* lo += mask ? half : 0 */

    sub     %rax, %r9                   /* len -= half (lane independent) */
    cmp     $1, %r9
    ja      .search

    /* len == 1: answer = lo + (sorted[lo] < key) */
    vpgatherqq %ymm5, (%rsi,%ymm0,8), %ymm2   /* sorted[lo] */
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpsrlq  $63, %ymm3, %ymm3           /* all-ones (-1) -> 1 */
    vpaddq  %ymm3, %ymm0, %ymm0         /* lo += (sorted[lo] < key) */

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
    mov     %r9, %rax
    shr     $1, %rax                    /* rax = half */
    lea     -1(%rax), %r12              /* probe index = lo + half - 1 */
    add     %rdx, %r12
    mov     (%rsi,%r12,8), %r13         /* r13 = sorted[probe] */
    cmp     %r11, %r13
    jge     .skip                       /* sorted[probe] >= key: stay */
    add     %rax, %rdx                  /* lo += half */
.skip:
    sub     %rax, %r9                   /* len -= half */
    cmp     $1, %r9
    ja      .tsearch

    mov     (%rsi,%rdx,8), %r13         /* sorted[lo] */
    cmp     %r11, %r13
    setl    %al                         /* al = (sorted[lo] < key) */
    movzx   %al, %eax
    add     %rax, %rdx                  /* lo += carry-in result */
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
