/* void axpy(long n, double a, const double *x, double *y)
 *   for (i = 0; i < n; i++) y[i] = a * x[i] + y[i];
 *
 * Arguments (System V AMD64):
 *   %rdi = n, %xmm0 = a, %rsi = x, %rdx = y
 *
 * Uses separate multiply and add (no FMA), so results match the
 * C expression a*x[i] + y[i] exactly under IEEE-754 rounding.
 */

    .text
    .globl  axpy
    .type   axpy, @function

axpy:
    testq   %rdi, %rdi
    jle     .Lret_plain             # n <= 0: nothing to do

    vbroadcastsd %xmm0, %ymm0       # ymm0 = {a, a, a, a}
    xorl    %eax, %eax              # i = 0

    # ---- main loop: 8 doubles per iteration (two ymm) ----
.Lloop8:
    leaq    8(%rax), %r9
    cmpq    %rdi, %r9
    jg      .Lloop4                 # fewer than 8 left
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd 32(%rsi,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1     # a * x
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1   # + y
    vaddpd  32(%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm1, (%rdx,%rax,8)
    vmovupd %ymm2, 32(%rdx,%rax,8)
    addq    $8, %rax
    jmp     .Lloop8

    # ---- 4 doubles per iteration ----
.Lloop4:
    leaq    4(%rax), %r9
    cmpq    %rdi, %r9
    jg      .Ltail
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax

    # ---- scalar tail: 0..3 remaining elements ----
.Ltail:
    cmpq    %rdi, %rax
    jge     .Ldone_avx
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    incq    %rax
    jmp     .Ltail

.Ldone_avx:
    vzeroupper                      # avoid AVX/SSE transition penalties
.Lret_plain:
    ret

    .size   axpy, .-axpy

    .section .note.GNU-stack, "", @progbits
