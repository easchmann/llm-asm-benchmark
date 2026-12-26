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
 */
axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Decide between AVX and SSE2 path by checking CPU support. */
    /* Preserve registers we clobber for CPUID. */
    pushq   %rbx

    /* Check OSXSAVE + AVX via CPUID leaf 1 */
    movl    $1, %eax
    xorl    %ecx, %ecx
    cpuid
    /* ECX bit 27 = OSXSAVE, bit 28 = AVX */
    movl    %ecx, %r8d
    andl    $0x18000000, %r8d
    cmpl    $0x18000000, %r8d
    jne     .Lsse_entry

    /* Check XCR0 for XMM (bit1) and YMM (bit2) state saving */
    xorl    %ecx, %ecx
    xgetbv
    andl    $0x6, %eax
    cmpl    $0x6, %eax
    jne     .Lsse_entry

    popq    %rbx
    jmp     .Lavx_entry

.Lsse_entry:
    popq    %rbx
    jmp     .Lsse

/* ---------------- AVX path ---------------- */
.Lavx_entry:
    vbroadcastsd %xmm0, %ymm1        /* ymm1 = a broadcast */
    xorq    %rax, %rax               /* index i */

    movq    %rdi, %rcx
    andq    $-16, %rcx               /* multiple-of-16 count */
    jz      .Lavx_tail4_setup

.Lavx_loop16:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmovupd 64(%rsi,%rax,8), %ymm4
    vmovupd 96(%rsi,%rax,8), %ymm5

    vmovupd (%rdx,%rax,8), %ymm6
    vmovupd 32(%rdx,%rax,8), %ymm7
    vmovupd 64(%rdx,%rax,8), %ymm8
    vmovupd 96(%rdx,%rax,8), %ymm9

    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5

    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4
    vaddpd  %ymm9, %ymm5, %ymm5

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
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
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
.Lsse:
    movapd  %xmm0, %xmm1
    unpcklpd %xmm1, %xmm1            /* xmm1 = {a, a} */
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
    jae     .Ldone

    movsd   (%rsi,%rax,8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%rdx,%rax,8), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdx,%rax,8)

.Ldone:
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
