/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * For every key, writes into idx[] the first position p in [0, n] with
 * sorted[p] >= key (or n if there is no such position).  sorted is
 * non-decreasing, duplicates allowed.
 *
 * AVX2 4-lane binary search: four keys share one sorted array but keep their
 * own lo / hi lanes, so one binary-search step handles 4 keys at once.
 * The 4 lane midpoints are read with 4 scalar 64-bit loads (portable
 * alternative to vpgatherqq).  A scalar loop handles the q & 3 leftover keys.
 *
 * Callee-saved: rbx = sorted, rbp = n, r12 = keys, r13 = idx,
 *               r14 = q >> 2 groups left, r15 = q & 3 keys left,
 *               r11 = number of vector steps = floor(log2 n) + 1
 * Scratch:      rax, rcx, rdx, rsi, r9, r10 and the YMM registers.
 */
        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbp                  /* n      */
        movq    %rsi, %rbx                  /* sorted */
        movq    %rcx, %r12                  /* keys   */
        movq    %r8,  %r13                  /* idx    */

        /* ymm13 = {1,1,1,1}, used to form mid + 1 */
        movq    $1, %r9
        vpbroadcastq %r9, %ymm13

        movq    %rdx, %r15
        andq    $3, %r15                    /* tail   = q & 3   */
        shrq    $2, %rdx
        movq    %rdx, %r14                  /* groups = q >> 2  */

        /* steps = floor(log2(n)) + 1   (n >= 1) */
        bsrq    %rbp, %r11
        incq    %r11

        testq   %r14, %r14
        jz      .Ltail

        .p2align 4
.Lvec_group:
        vmovdqu (%r12), %ymm0               /* ymm0 = 4 keys */
        vpxor   %ymm1, %ymm1, %ymm1         /* lo = 0        */
        vpbroadcastq %rbp, %ymm2            /* hi = n        */
        movq    %r11, %r9                   /* step counter  */

        .p2align 4
.Lvec_step:
        /* mid = lo + ((hi - lo) >> 1) */
        vpsubq   %ymm1, %ymm2, %ymm3        /* ymm3 = hi - lo        */
        vpsrlq   $1, %ymm3, %ymm3           /* ymm3 = (hi - lo) >> 1 */
        vpaddq   %ymm1, %ymm3, %ymm4        /* ymm4 = mid            */

        /* active lanes: hi > lo ; converged lanes read index 0 (always in range) */
        vpcmpgtq %ymm1, %ymm2, %ymm5        /* ymm5 = (hi > lo) ? -1 : 0 */
        vpand    %ymm5, %ymm4, %ymm6        /* ymm6 = active ? mid : 0   */

        /* read sorted[ mid .. mid ], 4 scalar 64-bit loads */
        vmovq    %xmm6, %rax
        vpextrq  $1, %xmm6, %rcx
        vextracti128 $1, %ymm6, %xmm15
        vmovq    %xmm15, %rdx
        vpextrq  $1, %xmm15, %rsi

        movq     (%rbx,%rax,8), %rax
        movq     (%rbx,%rcx,8), %rcx
        movq     (%rbx,%rdx,8), %rdx
        movq     (%rbx,%rsi,8), %rsi

        vmovq    %rax, %xmm7
        vpinsrq  $1, %rcx, %xmm7, %xmm7
        vmovq    %rdx, %xmm14
        vpinsrq  $1, %rsi, %xmm14, %xmm14
        vinserti128 $1, %xmm14, %ymm7, %ymm7   /* ymm7 = 4 values */

        /* cond = (key > value), signed 64-bit */
        vpcmpgtq %ymm7, %ymm0, %ymm8

        /* m1 = act & cond ; m2 = act & ~cond */
        vpand    %ymm8, %ymm5, %ymm9
        vpandn   %ymm5, %ymm8, %ymm10

        vpaddq   %ymm13, %ymm4, %ymm11      /* ymm11 = mid + 1 */

        /* lo = m1 ? mid+1 : lo ;  hi = m2 ? mid : hi */
        vpblendvb %ymm9,  %ymm11, %ymm1, %ymm1
        vpblendvb %ymm10, %ymm4,  %ymm2, %ymm2

        decq    %r9
        jnz     .Lvec_step

        /* every lane converged: lo == answer */
        vmovdqu %ymm1, (%r13)
        addq    $32, %r12
        addq    $32, %r13
        decq    %r14
        jnz     .Lvec_group

        .p2align 4
.Ltail:
        testq   %r15, %r15
        jz      .Ldone

        .p2align 4
.Ltail_key:
        movq    (%r12), %rcx                /* key               */
        addq    $8, %r12
        xorl    %eax, %eax                  /* lo = 0            */
        movq    %rbp, %rdx                  /* hi = n            */

        .p2align 4
.Ltail_search:
        cmpq    %rdx, %rax
        jae     .Ltail_store                /* lo == hi: done    */
        leaq    (%rax,%rdx), %r9
        shrq    $1, %r9                     /* mid = (lo+hi)>>1  */
        movq    (%rbx,%r9,8), %r10          /* value = sorted[mid] */
        leaq    1(%r9), %r11                /* mid + 1           */
        cmpq    %r10, %rcx                  /* key vs value (signed) */
        cmovgq  %r11, %rax                  /* key >  value: lo = mid+1 */
        cmovleq %r9, %rdx                   /* key <= value: hi = mid   */
        jmp     .Ltail_search

.Ltail_store:
        movq    %rax, (%r13)
        addq    $8, %r13
        decq    %r15
        jnz     .Ltail_key

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound

