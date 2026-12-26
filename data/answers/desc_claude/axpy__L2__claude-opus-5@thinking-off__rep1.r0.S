    .text
    .globl axpy
    .type axpy, @function

/*
 * void axpy(long n, double a, const double *x, double *y)
 *   rdi = n
 *   xmm0 = a
 *   rsi = x
 *   rdx = y
 *
 * y[i] = a * x[i] + y[i]
 *
 * Uses AVX/AVX2 when available (checked at runtime via CPUID),
 * otherwise falls back to SSE2.
 */

axpy:
    testq   %rdi, %rdi
    jle     .Lret

    /* ---- runtime feature detection: AVX + OSXSAVE + FMA ---- */
    pushq   %rbx
    movq    %rdx, %r8            /* r8 = y   (keep away from cpuid clobbers) */
    movq    %rsi, %r9            /* r9 = x */
    movq    %rdi, %r10           /* r10 = n */
    movsd   %xmm0, -16(%rsp)     /* preserve a across cpuid/xgetbv */

    movl    $1, %eax
    xorl    %ecx, %ecx
    cpuid                        /* clobbers eax,ebx,ecx,edx */

    movl    %ecx, %r11d          /* save feature bits */
    /* OSXSAVE = bit 27, AVX = bit 28 */
    movl    %r11d, %eax
    andl    $0x18000000, %eax
    cmpl    $0x18000000, %eax
    jne     .Lsse_setup

    /* check XCR0 for XMM (bit1) and YMM (bit2) state saved by OS */
    xorl    %ecx, %ecx
    xgetbv                       /* -> edx:eax */
    andl    $0x6, %eax
    cmpl    $0x6, %eax
    jne     .Lsse_setup

    /* FMA = ecx bit 12 */
    movl    %r11d, %eax
    andl    $0x1000, %eax
    movq    %r8,  %rdx
    movq    %r9,  %rsi
    movq    %r10, %rdi
    movsd   -16(%rsp), %xmm0
    popq    %rbx
    testl   %eax, %eax
    jnz     .Lavx_fma
    jmp     .Lavx_nofma

.Lsse_setup:
    movq    %r8,  %rdx
    movq    %r9,  %rsi
    movq    %r10, %rdi
    movsd   -16(%rsp), %xmm0
    popq    %rbx
    jmp     .Lsse2

/* =====================================================================
 * AVX2 + FMA path
 * ===================================================================== */
.Lavx_fma:
    vbroadcastsd %xmm0, %ymm0        /* ymm0 = a,a,a,a */
    xorq    %rax, %rax               /* index i */

    movq    %rdi, %rcx
    andq    $-16, %rcx               /* rcx = n rounded down to mult of 16 */
    jz      .Lf_tail8_check

.Lf_loop16:
    vmovupd   (%rsi,%rax,8), %ymm1
    vmovupd 32(%rsi,%rax,8), %ymm2
    vmovupd 64(%rsi,%rax,8), %ymm3
    vmovupd 96(%rsi,%rax,8), %ymm4
    vmovupd   (%rdx,%rax,8), %ymm5
    vmovupd 32(%rdx,%rax,8), %ymm6
    vmovupd 64(%rdx,%rax,8), %ymm7
    vmovupd 96(%rdx,%rax,8), %ymm8
    vfmadd231pd %ymm0, %ymm1, %ymm5
    vfmadd231pd %ymm0, %ymm2, %ymm6
    vfmadd231pd %ymm0, %ymm3, %ymm7
    vfmadd231pd %ymm0, %ymm4, %ymm8
    vmovupd %ymm5,   (%rdx,%rax,8)
    vmovupd %ymm6, 32(%rdx,%rax,8)
    vmovupd %ymm7, 64(%rdx,%rax,8)
    vmovupd %ymm8, 96(%rdx,%rax,8)
    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lf_loop16

.Lf_tail8_check:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $8, %rcx
    jb      .Lf_tail4_check
    vmovupd   (%rsi,%rax,8), %ymm1
    vmovupd 32(%rsi,%rax,8), %ymm2
    vmovupd   (%rdx,%rax,8), %ymm5
    vmovupd 32(%rdx,%rax,8), %ymm6
    vfmadd231pd %ymm0, %ymm1, %ymm5
    vfmadd231pd %ymm0, %ymm2, %ymm6
    vmovupd %ymm5,   (%rdx,%rax,8)
    vmovupd %ymm6, 32(%rdx,%rax,8)
    addq    $8, %rax

.Lf_tail4_check:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $4, %rcx
    jb      .Lf_tail2_check
    vmovupd   (%rsi,%rax,8), %ymm1
    vmovupd   (%rdx,%rax,8), %ymm5
    vfmadd231pd %ymm0, %ymm1, %ymm5
    vmovupd %ymm5,   (%rdx,%rax,8)
    addq    $4, %rax

.Lf_tail2_check:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $2, %rcx
    jb      .Lf_tail1_check
    vmovupd   (%rsi,%rax,8), %xmm1
    vmovupd   (%rdx,%rax,8), %xmm5
    vfmadd231pd %xmm0, %xmm1, %xmm5
    vmovupd %xmm5,   (%rdx,%rax,8)
    addq    $2, %rax

.Lf_tail1_check:
    cmpq    %rdi, %rax
    jae     .Lf_done
    vmovsd    (%rsi,%rax,8), %xmm1
    vmovsd    (%rdx,%rax,8), %xmm5
    vfmadd231sd %xmm0, %xmm1, %xmm5
    vmovsd  %xmm5,   (%rdx,%rax,8)

.Lf_done:
    vzeroupper
    ret

/* =====================================================================
 * AVX (no FMA) path
 * ===================================================================== */
.Lavx_nofma:
    vbroadcastsd %xmm0, %ymm0
    xorq    %rax, %rax

    movq    %rdi, %rcx
    andq    $-16, %rcx
    jz      .Ln_tail8_check

.Ln_loop16:
    vmulpd    (%rsi,%rax,8), %ymm0, %ymm1
    vmulpd  32(%rsi,%rax,8), %ymm0, %ymm2
    vmulpd  64(%rsi,%rax,8), %ymm0, %ymm3
    vmulpd  96(%rsi,%rax,8), %ymm0, %ymm4
    vaddpd    (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  32(%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  64(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  96(%rdx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm1,   (%rdx,%rax,8)
    vmovupd %ymm2, 32(%rdx,%rax,8)
    vmovupd %ymm3, 64(%rdx,%rax,8)
    vmovupd %ymm4, 96(%rdx,%rax,8)
    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Ln_loop16

.Ln_tail8_check:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $8, %rcx
    jb      .Ln_tail4_check
    vmulpd    (%rsi,%rax,8), %ymm0, %ymm1
    vmulpd  32(%rsi,%rax,8), %ymm0, %ymm2
    vaddpd    (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  32(%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm1,   (%rdx,%rax,8)
    vmovupd %ymm2, 32(%rdx,%rax,8)
    addq    $8, %rax

.Ln_tail4_check:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $4, %rcx
    jb      .Ln_tail2_check
    vmulpd    (%rsi,%rax,8), %ymm0, %ymm1
    vaddpd    (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1,   (%rdx,%rax,8)
    addq    $4, %rax

.Ln_tail2_check:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $2, %rcx
    jb      .Ln_tail1_check
    vmulpd    (%rsi,%rax,8), %xmm0, %xmm1
    vaddpd    (%rdx,%rax,8), %xmm1, %xmm1
    vmovupd %xmm1,   (%rdx,%rax,8)
    addq    $2, %rax

.Ln_tail1_check:
    cmpq    %rdi, %rax
    jae     .Ln_done
    vmulsd    (%rsi,%rax,8), %xmm0, %xmm1
    vaddsd    (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1,   (%rdx,%rax,8)

.Ln_done:
    vzeroupper
    ret

/* =====================================================================
 * SSE2 fallback
 * ===================================================================== */
.Lsse2:
    unpcklpd %xmm0, %xmm0            /* xmm0 = a,a */
    xorq    %rax, %rax

    movq    %rdi, %rcx
    andq    $-8, %rcx
    jz      .Ls_tail4_check

.Ls_loop8:
    movupd    (%rsi,%rax,8), %xmm1
    movupd  16(%rsi,%rax,8), %xmm2
    movupd  32(%rsi,%rax,8), %xmm3
    movupd  48(%rsi,%rax,8), %xmm4
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    mulpd   %xmm0, %xmm3
    mulpd   %xmm0, %xmm4
    movupd    (%rdx,%rax,8), %xmm5
    movupd  16(%rdx,%rax,8), %xmm6
    movupd  32(%rdx,%rax,8), %xmm7
    movupd  48(%rdx,%rax,8), %xmm8
    addpd   %xmm5, %xmm1
    addpd   %xmm6, %xmm2
    addpd   %xmm7, %xmm3
    addpd   %xmm8, %xmm4
    movupd  %xmm1,   (%rdx,%rax,8)
    movupd  %xmm2, 16(%rdx,%rax,8)
    movupd  %xmm3, 32(%rdx,%rax,8)
    movupd  %xmm4, 48(%rdx,%rax,8)
    addq    $8, %rax
    cmpq    %rcx, %rax
    jb      .Ls_loop8

.Ls_tail4_check:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $4, %rcx
    jb      .Ls_tail2_check
    movupd    (%rsi,%rax,8), %xmm1
    movupd  16(%rsi,%rax,8), %xmm2
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    movupd    (%rdx,%rax,8), %xmm5
    movupd  16(%rdx,%rax,8), %xmm6
    addpd   %xmm5, %xmm1
    addpd   %xmm6, %xmm2
    movupd  %xmm1,   (%rdx,%rax,8)
    movupd  %xmm2, 16(%rdx,%rax,8)
    addq    $4, %rax

.Ls_tail2_check:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $2, %rcx
    jb      .Ls_tail1_check
    movupd    (%rsi,%rax,8), %xmm1
    mulpd   %xmm0, %xmm1
    movupd    (%rdx,%rax,8), %xmm5
    addpd   %xmm5, %xmm1
    movupd  %xmm1,   (%rdx,%rax,8)
    addq    $2, %rax

.Ls_tail1_check:
    cmpq    %rdi, %rax
    jae     .Lret
    movsd     (%rsi,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd     (%rdx,%rax,8), %xmm5
    addsd   %xmm5, %xmm1
    movsd   %xmm1,   (%rdx,%rax,8)

.Lret:
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
