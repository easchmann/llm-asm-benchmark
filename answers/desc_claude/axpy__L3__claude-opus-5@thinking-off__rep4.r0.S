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
 * y[i] += a * x[i]
 *
 * Uses AVX/AVX2 when available (detected at runtime via CPUID),
 * otherwise falls back to SSE2.
 */
axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    /* --- runtime feature detection (AVX + OSXSAVE) --- */
    pushq   %rbx
    movq    %rdx, %r8               /* save y */
    movq    %rsi, %r9               /* save x */

    movl    $1, %eax
    xorl    %ecx, %ecx
    cpuid
    /* ECX bit 27 = OSXSAVE, bit 28 = AVX, bit 12 = FMA */
    movl    %ecx, %r10d
    movl    $0x18000000, %eax       /* bits 27 and 28 */
    andl    %eax, %r10d
    cmpl    %eax, %r10d
    jne     .Lno_avx

    xorl    %ecx, %ecx
    xgetbv                          /* -> edx:eax */
    andl    $6, %eax                /* XMM and YMM state enabled */
    cmpl    $6, %eax
    jne     .Lno_avx

    /* FMA available? ECX bit 12 */
    movl    %ecx, %ebx              /* (ecx clobbered by xgetbv; reload) */
    movl    $1, %eax
    xorl    %ecx, %ecx
    cpuid
    movl    %ecx, %r10d             /* feature bits again */

    movq    %r9, %rsi
    movq    %r8, %rdx
    popq    %rbx

    testl   $0x1000, %r10d          /* FMA */
    jnz     .Lavx_fma
    jmp     .Lavx_nofma

.Lno_avx:
    movq    %r9, %rsi
    movq    %r8, %rdx
    popq    %rbx
    jmp     .Lsse

/* ===================== AVX + FMA path ===================== */
.Lavx_fma:
    vbroadcastsd %xmm0, %ymm15      /* a in all lanes */
    xorq    %rax, %rax

    movq    %rdi, %rcx
    andq    $-16, %rcx
    jz      .Lfma_tail8
.Lfma_loop16:
    vmovupd (%rsi,%rax,8), %ymm0
    vmovupd 32(%rsi,%rax,8), %ymm1
    vmovupd 64(%rsi,%rax,8), %ymm2
    vmovupd 96(%rsi,%rax,8), %ymm3
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd 32(%rdx,%rax,8), %ymm5
    vmovupd 64(%rdx,%rax,8), %ymm6
    vmovupd 96(%rdx,%rax,8), %ymm7
    vfmadd231pd %ymm15, %ymm0, %ymm4
    vfmadd231pd %ymm15, %ymm1, %ymm5
    vfmadd231pd %ymm15, %ymm2, %ymm6
    vfmadd231pd %ymm15, %ymm3, %ymm7
    vmovupd %ymm4, (%rdx,%rax,8)
    vmovupd %ymm5, 32(%rdx,%rax,8)
    vmovupd %ymm6, 64(%rdx,%rax,8)
    vmovupd %ymm7, 96(%rdx,%rax,8)
    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lfma_loop16

.Lfma_tail8:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $8, %rcx
    jb      .Lfma_tail4
    vmovupd (%rsi,%rax,8), %ymm0
    vmovupd 32(%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd 32(%rdx,%rax,8), %ymm5
    vfmadd231pd %ymm15, %ymm0, %ymm4
    vfmadd231pd %ymm15, %ymm1, %ymm5
    vmovupd %ymm4, (%rdx,%rax,8)
    vmovupd %ymm5, 32(%rdx,%rax,8)
    addq    $8, %rax

.Lfma_tail4:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $4, %rcx
    jb      .Lfma_tail2
    vmovupd (%rsi,%rax,8), %ymm0
    vmovupd (%rdx,%rax,8), %ymm4
    vfmadd231pd %ymm15, %ymm0, %ymm4
    vmovupd %ymm4, (%rdx,%rax,8)
    addq    $4, %rax

.Lfma_tail2:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $2, %rcx
    jb      .Lfma_tail1
    vmovupd (%rsi,%rax,8), %xmm0
    vmovupd (%rdx,%rax,8), %xmm4
    vfmadd231pd %xmm15, %xmm0, %xmm4
    vmovupd %xmm4, (%rdx,%rax,8)
    addq    $2, %rax

.Lfma_tail1:
    cmpq    %rdi, %rax
    jae     .Lavx_done
    vmovsd  (%rsi,%rax,8), %xmm0
    vmovsd  (%rdx,%rax,8), %xmm4
    vfmadd231sd %xmm15, %xmm0, %xmm4
    vmovsd  %xmm4, (%rdx,%rax,8)

.Lavx_done:
    vzeroupper
    ret

/* ===================== AVX (no FMA) path ===================== */
.Lavx_nofma:
    vbroadcastsd %xmm0, %ymm15
    xorq    %rax, %rax

    movq    %rdi, %rcx
    andq    $-16, %rcx
    jz      .Lavx_tail8
.Lavx_loop16:
    vmovupd (%rsi,%rax,8), %ymm0
    vmovupd 32(%rsi,%rax,8), %ymm1
    vmovupd 64(%rsi,%rax,8), %ymm2
    vmovupd 96(%rsi,%rax,8), %ymm3
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vaddpd  32(%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  64(%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  96(%rdx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm0, (%rdx,%rax,8)
    vmovupd %ymm1, 32(%rdx,%rax,8)
    vmovupd %ymm2, 64(%rdx,%rax,8)
    vmovupd %ymm3, 96(%rdx,%rax,8)
    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lavx_loop16

.Lavx_tail8:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $8, %rcx
    jb      .Lavx_tail4
    vmovupd (%rsi,%rax,8), %ymm0
    vmovupd 32(%rsi,%rax,8), %ymm1
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vaddpd  32(%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm0, (%rdx,%rax,8)
    vmovupd %ymm1, 32(%rdx,%rax,8)
    addq    $8, %rax

.Lavx_tail4:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $4, %rcx
    jb      .Lavx_tail2
    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)
    addq    $4, %rax

.Lavx_tail2:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $2, %rcx
    jb      .Lavx_tail1
    vmovupd (%rsi,%rax,8), %xmm0
    vmulpd  %xmm15, %xmm0, %xmm0
    vaddpd  (%rdx,%rax,8), %xmm0, %xmm0
    vmovupd %xmm0, (%rdx,%rax,8)
    addq    $2, %rax

.Lavx_tail1:
    cmpq    %rdi, %rax
    jae     .Lavx_done
    vmovsd  (%rsi,%rax,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)
    vzeroupper
    ret

/* ===================== SSE2 fallback ===================== */
.Lsse:
    unpcklpd %xmm0, %xmm0           /* a | a */
    movapd  %xmm0, %xmm7
    xorq    %rax, %rax

    movq    %rdi, %rcx
    andq    $-8, %rcx
    jz      .Lsse_tail4
.Lsse_loop8:
    movupd  (%rsi,%rax,8), %xmm0
    movupd  16(%rsi,%rax,8), %xmm1
    movupd  32(%rsi,%rax,8), %xmm2
    movupd  48(%rsi,%rax,8), %xmm3
    mulpd   %xmm7, %xmm0
    mulpd   %xmm7, %xmm1
    mulpd   %xmm7, %xmm2
    mulpd   %xmm7, %xmm3
    movupd  (%rdx,%rax,8), %xmm4
    movupd  16(%rdx,%rax,8), %xmm5
    addpd   %xmm4, %xmm0
    addpd   %xmm5, %xmm1
    movupd  32(%rdx,%rax,8), %xmm4
    movupd  48(%rdx,%rax,8), %xmm5
    addpd   %xmm4, %xmm2
    addpd   %xmm5, %xmm3
    movupd  %xmm0, (%rdx,%rax,8)
    movupd  %xmm1, 16(%rdx,%rax,8)
    movupd  %xmm2, 32(%rdx,%rax,8)
    movupd  %xmm3, 48(%rdx,%rax,8)
    addq    $8, %rax
    cmpq    %rcx, %rax
    jb      .Lsse_loop8

.Lsse_tail4:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $4, %rcx
    jb      .Lsse_tail2
    movupd  (%rsi,%rax,8), %xmm0
    movupd  16(%rsi,%rax,8), %xmm1
    mulpd   %xmm7, %xmm0
    mulpd   %xmm7, %xmm1
    movupd  (%rdx,%rax,8), %xmm4
    movupd  16(%rdx,%rax,8), %xmm5
    addpd   %xmm4, %xmm0
    addpd   %xmm5, %xmm1
    movupd  %xmm0, (%rdx,%rax,8)
    movupd  %xmm1, 16(%rdx,%rax,8)
    addq    $4, %rax

.Lsse_tail2:
    movq    %rdi, %rcx
    subq    %rax, %rcx
    cmpq    $2, %rcx
    jb      .Lsse_tail1
    movupd  (%rsi,%rax,8), %xmm0
    mulpd   %xmm7, %xmm0
    movupd  (%rdx,%rax,8), %xmm4
    addpd   %xmm4, %xmm0
    movupd  %xmm0, (%rdx,%rax,8)
    addq    $2, %rax

.Lsse_tail1:
    cmpq    %rdi, %rax
    jae     .Ldone
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   (%rdx,%rax,8), %xmm0
    movsd   %xmm0, (%rdx,%rax,8)

.Ldone:
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
