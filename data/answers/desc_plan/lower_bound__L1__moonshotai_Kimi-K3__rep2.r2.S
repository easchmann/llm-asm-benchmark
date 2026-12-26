/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V arguments:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Branchless binary search per query (length sequence depends only on n):
 *   base = 0; len = n;
 *   while (len > 1) {
 *       half = len >> 1;
 *       if (sorted[base + half] < key) base += half;      signed compare
 *       len -= half;
 *   }
 *   idx[t] = base + (sorted[base] < key);
 *
 * The invariant base + len <= n guarantees every accessed index is in
 * [0, n-1], so an out-of-range result (idx == n) never reads sorted[n].
 *
 * AVX2 path processes 4 keys in lockstep (half/len identical across lanes,
 * one full-mask gather per step); a scalar loop handles the last q % 4.
 *
 * NOTE: broadcasting 'half' must go through an XMM register:
 *   vpbroadcastq %rax, %ymm4   is NOT an AVX2 instruction (GPR-source
 * broadcast exists only as an AVX-512VL EVEX encoding which GAS would
 * silently emit -> #UD/SIGILL on non-AVX-512 CPUs). Use
 *   vmovq %rax, %xmm4; vpbroadcastq %xmm4, %ymm4
 * which is a true AVX2 VEX form.
 */
    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r10
    andq    $-4, %r10                 /* r10 = q & -4 (vector query count) */

    vpcmpeqd %ymm7, %ymm7, %ymm7      /* ymm7 = all-ones (gather mask source) */
    vpsrlq  $63, %ymm7, %ymm8         /* ymm8 = {1,1,1,1} */

    xorl    %r9d, %r9d                /* r9 = t = 0 */

    cmpq    %r10, %r9
    jae     .Ltail_check              /* skip vector part when q < 4 */

    .p2align 4
.Lvec_loop:
    vmovdqu (%rcx,%r9,8), %ymm1       /* ymm1 = keys[t..t+3] */
    vpxor   %ymm0, %ymm0, %ymm0       /* ymm0 = per-lane base = 0 */
    movq    %rdi, %r11                /* r11 = len = n (same for all lanes) */

    cmpq    $1, %r11
    jbe     .Lvec_finish              /* n == 1: skip search */
    .p2align 4
.Lvec_inner:
    movq    %r11, %rax
    shrq    $1, %rax                  /* rax = half = len >> 1 */
    vmovq   %rax, %xmm4
    vpbroadcastq %xmm4, %ymm4         /* ymm4 = {half, half, half, half} */
    vpaddq  %ymm0, %ymm4, %ymm3       /* ymm3 = mid = base + half */
    vmovdqa %ymm7, %ymm6              /* reload mask (gather zeroes it) */
    vpgatherqq %ymm6, (%rsi,%ymm3,8), %ymm2   /* ymm2 = sorted[mid], in bounds */
    vpcmpgtq %ymm2, %ymm1, %ymm5      /* mask = key > sorted[mid] == sorted[mid] < key */
    vpand   %ymm4, %ymm5, %ymm3       /* ymm3 = half & mask */
    vpaddq  %ymm3, %ymm0, %ymm0       /* base += half where mask set */
    subq    %rax, %r11                /* len -= half (stays >= 1) */
    cmpq    $1, %r11
    ja      .Lvec_inner

.Lvec_finish:
    /* len == 1 in every lane: idx = base + (sorted[base] < key) */
    vmovdqa %ymm7, %ymm6
    vpgatherqq %ymm6, (%rsi,%ymm0,8), %ymm2   /* ymm2 = sorted[base], base <= n-1 */
    vpcmpgtq %ymm2, %ymm1, %ymm5      /* mask = (sorted[base] < key) */
    vpand   %ymm8, %ymm5, %ymm3       /* ymm3 = 1 where mask set */
    vpaddq  %ymm3, %ymm0, %ymm0       /* base += 0/1 */
    vmovdqu %ymm0, (%r8,%r9,8)        /* idx[t..t+3] = result */
    addq    $4, %r9
    cmpq    %r10, %r9
    jb      .Lvec_loop

.Ltail_check:
    cmpq    %rdx, %r9                 /* any remaining queries (q % 4)? */
    jae     .Ldone

    .p2align 4
.Lscalar_loop:
    xorq    %rbx, %rbx                /* rbx = base = 0 */
    movq    %rdi, %r12                /* r12 = len = n */
    movq    (%rcx,%r9,8), %r13        /* r13 = key */

    cmpq    $1, %r12
    jbe     .Lscalar_finish           /* n == 1: skip search */
    .p2align 4
.Lscalar_inner:
    movq    %r12, %r14
    shrq    $1, %r14                  /* r14 = half */
    leaq    (%rbx,%r14), %r15         /* r15 = mid = base + half */
    movq    (%rsi,%r15,8), %rax       /* rax = sorted[mid] */
    subq    %r14, %r12                /* len -= half */
    cmpq    %r13, %rax                /* sorted[mid] - key */
    cmovl   %r15, %rbx                /* if sorted[mid] < key: base = mid */
    cmpq    $1, %r12
    ja      .Lscalar_inner

.Lscalar_finish:
    movq    (%rsi,%rbx,8), %rax       /* rax = sorted[base] */
    xorq    %r14, %r14
    cmpq    %r13, %rax                /* sorted[base] - key */
    setl    %r14b                     /* r14 = (sorted[base] < key) */
    addq    %r14, %rbx
    movq    %rbx, (%r8,%r9,8)         /* idx[t] = result */
    incq    %r9
    cmpq    %rdx, %r9
    jb      .Lscalar_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
