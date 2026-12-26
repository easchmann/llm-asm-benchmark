    .text
    .globl axpy
    .type axpy, @function

/*
 * void axpy(long n, double a, const double *x, double *y)
 *   rdi  = n
 *   xmm0 = a
 *   rsi  = x
 *   rdx  = y
 *
 * y[i] = a * x[i] + y[i]
 *
 * NOTE: cpuid/xgetbv clobber eax/ebx/ecx/edx, so the y pointer (rdx)
 * must be saved across the feature detection.
 */
axpy:
    testq   %rdi, %rdi
    jle     .Ldone_early

    pushq   %rbx
    pushq   %rdx                /* save y (clobbered by cpuid/xgetbv) */
    pushq   %rsi                /* save x (just to be safe)          */

    movl    $1, %eax
    xorl    %ecx, %ecx
    cpuid
    /* ECX bit 27 = OSXSAVE, bit 28 = AVX */
    movl    %ecx, %r8d
    andl    $0x18000000, %r8d
    cmpl    $0x18000000, %r8d
    jne     .Lno_avx

    xorl    %ecx, %ecx
    xgetbv                      /* -> eax:edx */
    andl    $0x6, %eax          /* XMM state | YMM state */
    cmpl    $0x6, %eax
    jne     .Lno_avx

    popq    %rsi
    popq    %rdx
    popq    %rbx
    jmp     .Lavx_entry

.Lno_avx:
    popq    %rsi
    popq    %rdx
    popq    %rbx
    jmp     .Lsse_entry

/* ---------------- AVX path ---------------- */
.Lavx_entry:
    /* broadcast a into ymm1 without AVX2 (vbroadcastsd ymm,xmm is AVX2) */
    vmovddup %xmm0, %xmm1                   /* xmm1 = {a, a}            */
    vinsertf128 $1, %xmm1, %ymm1, %ymm1     /* ymm1 = {a, a, a, a}      */

    xorq    %rax, %rax                      /* i = 0 */

    movq    %rdi, %rcx
    andq    $-16, %rcx
    jz      .Lavx_tail4_setup

.Lavx_loop16:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmovupd 64(%rsi,%rax,8), %ymm4
    vmovupd 96(%rsi,%rax,8), %ymm5

    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5

    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  64(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  96(%rdx,%rax,8), %ymm5, %ymm5

    vmovupd %ymm2, (%rdx,%rax,8)
    vmovupd %ymm3, 32(%rdx,%rax,8)
    vmovupd %ymm4, 64(%rdx,%rax,8)
    vmovupd %ymm5, 96(%rdx,%rax,8)

    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lavx_loop16

.Lavx_tail4_setup:
    movq    %rdi, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jae     .Lavx_tail1_setup

.Lavx_loop4:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lavx_loop4

.Lavx_tail1_setup:
    cmpq    %rdi, %rax
    jae     .Lavx_end

.Lavx_loop1:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lavx_loop1

.Lavx_end:
    vzeroupper
    ret

/* ---------------- SSE2 path ---------------- */
.Lsse_entry:
    movapd  %xmm0, %xmm1
    unpcklpd %xmm1, %xmm1           /* xmm1 = {a, a} */
    xorq    %rax, %rax

    movq    %rdi, %rcx
    andq    $-8, %rcx
    jz      .Lsse_tail2_setup

.Lsse_loop8:
    movupd  (%rsi,%rax,8), %xmm2
    movupd  16(%rsi,%rax,8), %xmm3
    movupd  32(%rsi,%rax,8), %xmm4
    movupd  48(%rsi,%rax,8), %xmm5

    mulpd   %xmm1, %xmm2
    mulpd   %xmm1, %xmm3
    mulpd   %xmm1, %xmm4
    mulpd   %xmm1, %xmm5

    movupd  (%rdx,%rax,8), %xmm6
    movupd  16(%rdx,%rax,8), %xmm7
    addpd   %xmm6, %xmm2
    addpd   %xmm7, %xmm3
    movupd  32(%rdx,%rax,8), %xmm6
    movupd  48(%rdx,%rax,8), %xmm7
    addpd   %xmm6, %xmm4
    addpd   %xmm7, %xmm5

    movupd  %xmm2, (%rdx,%rax,8)
    movupd  %xmm3, 16(%rdx,%rax,8)
    movupd  %xmm4, 32(%rdx,%rax,8)
    movupd  %xmm5, 48(%rdx,%rax,8)

    addq    $8, %rax
    cmpq    %rcx, %rax
    jb      .Lsse_loop8

.Lsse_tail2_setup:
    movq    %rdi, %rcx
    andq    $-2, %rcx
    cmpq    %rcx, %rax
    jae     .Lsse_tail1_setup

.Lsse_loop2:
    movupd  (%rsi,%rax,8), %xmm2
    mulpd   %xmm1, %xmm2
    movupd  (%rdx,%rax,8), %xmm3
    addpd   %xmm3, %xmm2
    movupd  %xmm2, (%rdx,%rax,8)
    addq    $2, %rax
    cmpq    %rcx, %rax
    jb      .Lsse_loop2

.Lsse_tail1_setup:
    cmpq    %rdi, %rax
    jae     .Ldone_early

    movsd   (%rsi,%rax,8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%rdx,%rax,8), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdx,%rax,8)

.Ldone_early:
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
