/*
 * lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64 arguments:  n=%rdi  sorted=%rsi  q=%rdx  keys=%rcx  idx=%r8
 *
 * For every t in [0, q):
 *     idx[t] = smallest i with sorted[i] >= keys[t]    (== n if none)
 * i.e. std::lower_bound over the non-decreasing, possibly duplicated array.
 *
 * Branch-free per-query formulation (invariant: answer is in [base, base+len),
 * and "sorted[base+i] < key" for all such i below base... precisely:
 * every element before base is < key, every element at/after base+len is >= key):
 *
 *     base = 0;  len = n;
 *     while (len > 1) {
 *         half = len >> 1;
 *         if (sorted[base + half - 1] < key)  base += half;   /* skip 1st half */
 *         len -= half;                                        /* unconditional */
 *     }
 *     answer = base + (sorted[base] < key);
 *
 * The inner loop has no key-dependent branches (cmov / masked vector add).
 * Every probed index base+half-1 lies in [0, n-1], so no out-of-range reads.
 * The main path runs 4 queries in parallel with AVX2; if the host lacks
 * AVX2 (CPUID + XGETBV check) the same algorithm runs fully scalar, which
 * also handles the final q mod 4 queries.
 */
    .text
    .p2align 4
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    pushq   %r12
    pushq   %r13
    pushq   %rbx

    movq    %rdx, %r13              /* r13 = q (cpuid does not touch r13) */

    /* Is AVX2 usable?  Need OSXSAVE, XCR0 SSE+YMM enabled, and AVX2 bit. */
    pushq   %rcx                    /* cpuid clobbers rcx and rdx */
    pushq   %rdx
    movl    $1, %eax
    cpuid
    andl    $0x18000000, %ecx       /* bit27 OSXSAVE + bit28 AVX */
    cmpl    $0x18000000, %ecx
    jne     .Lscalar_only
    xorl    %ecx, %ecx
    xgetbv                          /* XCR0, low half in eax */
    andl    $0x6, %eax              /* XMM and YMM state enabled */
    cmpl    $0x6, %eax
    jne     .Lscalar_only
    movl    $7, %eax
    xorl    %ecx, %ecx              /* subleaf 0 */
    cpuid
    testl   $0x20, %ebx             /* ebx bit5 = AVX2 */
    jne     .Lavx2

.Lscalar_only:
    popq    %rdx
    popq    %rcx
    jmp     .Lscalar

    /*
     * AVX2 path: 4 queries per block.
     * Lane state: ymm0 = keys, ymm1 = base, ymm2 = len.
     * The length update is key-independent, so len is identical on all
     * lanes at all times: every lane runs exactly k = ceil(log2(n))
     * steps and ends with len == 1.  Hence probe indices base+half-1
     * (in [0, n-1]) and the final index base (in [0, n-1]) are in-bounds
     * for every lane, even lanes that could stop earlier.
     */
.Lavx2:
    popq    %rdx
    popq    %rcx

    movq    %r13, %r11
    shrq    $2, %r11                /* r11 = number of full 4-key blocks */
    movq    %r13, %r12
    andl    $3, %r12d               /* r12 = tail count, q mod 4 */

    /* k = ceil(log2(n)): 0 if n == 1, else floor(log2(n-1)) + 1 */
    leaq    -1(%rdi), %rax
    xorl    %ebx, %ebx              /* k = 0 */
    bsrq    %rax, %r10              /* ZF set iff rax == 0 (n == 1) */
    jz      .Lkdone
    leaq    1(%r10), %rbx           /* r10 = floor(log2(n-1)) */
.Lkdone:
    leaq    -8(%rsi), %r9           /* r9 = sorted - 8, gather base */

    .p2align 4
.Lblock:
    testq   %r11, %r11
    jz      .Ltail
    vmovdqu (%rcx), %ymm0           /* ymm0 = keys */
    vpxor   %ymm1, %ymm1, %ymm1     /* ymm1 = base = 0 */
    vmovq   %rdi, %xmm2
    vpbroadcastq %xmm2, %ymm2       /* ymm2 = len = n on every lane */
    movq    %rbx, %r10
    testq   %r10, %r10              /* n == 1: zero search steps */
    jz      .Lfinal
.Lstep:
    vpsrlq  $1, %ymm2, %ymm3        /* ymm3 = half = len >> 1 */
    vpaddq  %ymm3, %ymm1, %ymm4     /* ymm4 = base + half (probe lane) */
    vpcmpeqq %ymm7, %ymm7, %ymm7    /* mask all ones (gather zeroes it) */
    vpgatherqq %ymm7, (%r9,%ymm4,8), %ymm5  /* ymm5 = sorted[base+half-1] */
    vpcmpgtq %ymm5, %ymm0, %ymm6    /* ymm6 = (key > probed element) */
    vpand   %ymm3, %ymm6, %ymm5     /* ymm5 = probed < key ? half : 0 */
    vpaddq  %ymm5, %ymm1, %ymm1     /* base += ymm5 */
    vpsubq  %ymm3, %ymm2, %ymm2     /* len  -= half */
    decq    %r10
    jnz     .Lstep
.Lfinal:
    vpcmpeqq %ymm7, %ymm7, %ymm7
    vpgatherqq %ymm7, (%rsi,%ymm1,8), %ymm5 /* ymm5 = sorted[base] */
    vpcmpgtq %ymm5, %ymm0, %ymm6    /* ymm6 = (key > sorted[base]) */
    vpsubq  %ymm6, %ymm1, %ymm5     /* base - mask: mask lane is 0 or -1 */
    vmovdqu %ymm5, (%r8)            /* idx[0..3] */
    addq    $32, %rcx
    addq    $32, %r8
    decq    %r11
    jnz     .Lblock

.Ltail:
    vzeroupper
    movq    %r12, %r13              /* the last q mod 4 queries */
    testq   %r13, %r13
    jz      .Ldone

    /*
     * Scalar path: one query per iteration, same branch-free search.
     * r11 = key, r10 = base, rax = len, r9 = half, rdx = base + half.
     */
.Lscalar:
    testq   %r13, %r13
    jz      .Ldone
    .p2align 4
.Lquery:
    movq    (%rcx), %r11            /* key */
    xorl    %r10d, %r10d            /* base = 0 */
    movq    %rdi, %rax              /* len = n */
.Linner:
    cmpq    $1, %rax
    jbe     .Lfound                 /* len == 1 */
    movq    %rax, %r9
    shrq    $1, %r9                 /* half = len >> 1 */
    leaq    (%r10,%r9), %rdx        /* rdx = base + half */
    cmpq    %r11, -8(%rsi,%rdx,8)   /* sorted[base+half-1] vs key */
    cmovl   %rdx, %r10              /* probed < key: base = base + half */
    subq    %r9, %rax               /* len -= half */
    jmp     .Linner
.Lfound:
    cmpq    %r11, (%rsi,%r10,8)     /* sorted[base] vs key */
    setl    %r11b
    movzbl  %r11b, %r11d            /* sorted[base] < key ? 1 : 0 */
    addq    %r11, %r10              /* answer = base + that */
    movq    %r10, (%r8)             /* idx for this query */
    addq    $8, %rcx
    addq    $8, %r8
    decq    %r13
    jnz     .Lquery
.Ldone:
    popq    %rbx
    popq    %r13
    popq    %r12
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
