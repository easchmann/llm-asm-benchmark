/* dot product: double dot(long n, const double *x, const double *y) */
    .text
    .globl dot
    .type dot, @function
dot:
    /* n in rdi, x in rsi, y in rdx */
    vxorpd %ymm0, %ymm0, %ymm0       /* accumulator = 0 */

    /* vector count: rax = n & ~3 */
    movq    %rdi, %rax
    andq    $-4, %rax

    /* vector loop: for (i = 0; i < rax; i += 4) */
    xorl    %ecx, %ecx
.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lvector_done
    vmovupd (%rsi,%rcx,8), %ymm1     /* load x[i..i+3] */
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1 /* multiply by y[i..i+3] */
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Lvector_loop

.Lvector_done:
    /* reduce ymm0 to scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1    /* upper 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0      /* add upper to lower */
    vunpckhpd %xmm0, %xmm0, %xmm1    /* high lane of 128 */
    vaddsd  %xmm1, %xmm0, %xmm0      /* add to low lane */

    /* scalar tail: for (i = rax; i < n; ++i) */
    cmpq    %rdi, %rcx
    jge     .Lscalar_done
.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1     /* load x[i] */
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1 /* multiply by y[i] */
    vaddsd  %xmm1, %xmm0, %xmm0      /* add to accumulator */
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Lscalar_done:
    vzeroupper
    ret
    .size dot, .-dot
