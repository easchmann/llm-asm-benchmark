/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Strategy: process keys 4 at a time with AVX2 (branchless vector
 * binary search using vpgatherqq), finish the remainder with a
 * scalar loop.
 *
 * Per vector iteration, for each active lane (lo < hi):
 *   mid  = lo + (hi - lo) / 2
 *   cond = (sorted[mid] < key) = (key > sorted[mid])
 *   lo   = cond ? mid + 1 : lo
 *   hi   = cond ? hi      : mid
 */

    .text
    .p2align 4
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    movq    %rdx, %r11              /* r11 = q rounded down to a multiple of 4 */
    andq    $-4, %r11
    xorl    %r9d, %r9d              /* r9 = t = 0 */

    movl    $1, %eax
    vmovq   %rax, %xmm14
    vpbroadcastq %xmm14, %ymm14     /* ymm14 = {1,1,1,1} */

    cmpq    %r11, %r9
    jae     .Ltail_setup

    /* ---- vector loop: handles keys[t..t+3] per group ---- */
    .p2align 4
.Lvec_group:
    vmovdqu (%rcx,%r9,8), %ymm0     /* ymm0 = keys[t..t+3] */
    vpxor   %xmm1, %xmm1, %xmm1     /* ymm1 = lo = {0,0,0,0} */
    vmovq   %rdi, %xmm2
    vpbroadcastq %xmm2, %ymm2       /* ymm2 = hi = {n,n,n,n} */

    .p2align 4
.Lvec_iter:
    vpcmpgtq %ymm1, %ymm2, %ymm3    /* ymm3 = active mask: hi > lo */
    vptest  %ymm3, %ymm3
    jz      .Lvec_done              /* no lane has lo < hi -> finished */
    vmovdqa %ymm3, %ymm9            /* gather zeroes its mask; save it */
    vpsubq  %ymm1, %ymm2, %ymm8     /* hi - lo */
    vpsrlq  $1, %ymm8, %ymm8        /* (hi - lo) / 2 */
    vpaddq  %ymm1, %ymm8, %ymm4     /* ymm4 = mid = lo + (hi-lo)/2 */
    vpgatherqq %ymm3, (%rsi,%ymm4,8), %ymm5   /* ymm5 = sorted[mid], active lanes */
    vpcmpgtq %ymm5, %ymm0, %ymm6    /* cond = (key > sorted[mid]) */
    vpand   %ymm9, %ymm6, %ymm6     /* cond &= active */
    vpaddq  %ymm14, %ymm4, %ymm7    /* mid + 1 */
    vpblendvb %ymm6, %ymm7, %ymm1, %ymm1  /* lo = cond ? mid+1 : lo  */
    vpblendvb %ymm6, %ymm2, %ymm4, %ymm2  /* hi = cond ? hi    : mid */
    jmp     .Lvec_iter

.Lvec_done:
    vmovdqu %ymm1, (%r8,%r9,8)      /* idx[t..t+3] = lo */
    addq    $4, %r9
    cmpq    %r11, %r9
    jb      .Lvec_group

    /* ---- scalar tail for the remaining q & 3 keys ---- */
.Ltail_setup:
    leaq    (%r8,%rdx,8), %rdx      /* rdx = &idx[q] (end pointer) */
    leaq    (%rcx,%r9,8), %rcx      /* advance keys pointer by t */
    leaq    (%r8,%r9,8), %r8        /* advance idx pointer by t */
    cmpq    %rdx, %r8
    jae     .Lret

    .p2align 4
.Lscalar:
    movq    (%rcx), %r10            /* r10 = key */
    xorl    %eax, %eax              /* rax = lo = 0 */
    movq    %rdi, %r11              /* r11 = hi = n */
    .p2align 4
.Lbin:
    cmpq    %r11, %rax
    jae     .Lstore                 /* while (lo < hi) */
    movq    %r11, %r9
    subq    %rax, %r9
    shrq    $1, %r9
    addq    %rax, %r9               /* r9 = mid = lo + (hi-lo)/2 */
    cmpq    (%rsi,%r9,8), %r10      /* key vs sorted[mid] */
    jg      .Lsetlo                 /* sorted[mid] < key -> lo = mid+1 */
    movq    %r9, %r11               /* hi = mid */
    jmp     .Lbin
.Lsetlo:
    leaq    1(%r9), %rax            /* lo = mid + 1 */
    jmp     .Lbin
.Lstore:
    movq    %rax, (%r8)             /* *idx = lo */
    addq    $8, %rcx
    addq    $8, %r8
    cmpq    %rdx, %r8
    jb      .Lscalar

.Lret:
    vzeroupper
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
