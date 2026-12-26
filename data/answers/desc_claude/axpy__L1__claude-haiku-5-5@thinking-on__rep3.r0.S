/* void axpy(long n, double a, const double *x, double *y)
 *
 * y[i] = a * x[i] + y[i] for i in [0, n)
 *
 * Arguments (System V AMD64):
 *   %rdi = n
 *   %xmm0 = a
 *   %rsi = x
 *   %rdx = y
 *
 * Uses AVX/AVX2 (VEX-encoded) instructions. FMA is deliberately not used,
 * so the multiply and add round separately, matching the C expression
 * a * x[i] + y[i] without contraction.
 */

    .text
    .globl axpy
    .type axpy, @function

axpy:
    testq   %rdi, %rdi
    jle     .Ldone                  # n <= 0: nothing to do

    vbroadcastsd %xmm0, %ymm0       # ymm0 = {a, a, a, a}

    xorl    %eax, %eax              # i = 0
    movq    %rdi, %r8
    andq    $-8, %r8                # r8 = n rounded down to a multiple of 8
    movq    %rdi, %r9
    andq    $-4, %r9                # r9 = n rounded down to a multiple of 4

    # ---- main loop: 8 doubles per iteration ----
.Lloop8:
    cmpq    %r8, %rax
    jae     .Lloop4_check
    vmovupd     (%rsi,%rax,8), %ymm1
    vmovupd     32(%rsi,%rax,8), %ymm2
    vmulpd      %ymm0, %ymm1, %ymm1
    vmulpd      %ymm0, %ymm2, %ymm2
    vaddpd      (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd      32(%rdx,%rax,8), %ymm2, %ymm2
    vmovupd     %ymm1, (%rdx,%rax,8)
    vmovupd     %ymm2, 32(%rdx,%rax,8)
    addq    $8, %rax
    jmp     .Lloop8

    # ---- one 4-double block if at least 4 remain ----
.Lloop4_check:
    cmpq    %r9, %rax
    jae     .Lscalar_check
    vmovupd     (%rsi,%rax,8), %ymm1
    vmulpd      %ymm0, %ymm1, %ymm1
    vaddpd      (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd     %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    jmp     .Lloop4_check

    # ---- scalar tail (0..3 elements) ----
.Lscalar_check:
    cmpq    %rdi, %rax
    jae     .Lend
.Lscalar:
    vmovsd      (%rsi,%rax,8), %xmm1
    vmulsd      %xmm0, %xmm1, %xmm1
    vaddsd      (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd      %xmm1, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar

.Lend:
    vzeroupper                      # avoid AVX/SSE transition penalties
.Ldone:
    ret

    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
