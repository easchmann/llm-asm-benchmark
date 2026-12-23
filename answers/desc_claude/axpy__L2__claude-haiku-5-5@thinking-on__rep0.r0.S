/* void axpy(long n, double a, const double *x, double *y)
 *   y[i] = a * x[i] + y[i]  for i in [0, n)
 *
 * SysV AMD64 ABI:
 *   rdi = n, xmm0 = a, rsi = x, rdx = y
 *
 * Uses AVX/AVX2 (VEX-encoded) instructions. Multiply and add are kept
 * separate (no FMA), so each result matches the scalar expression
 * a*x[i] + y[i] exactly.
 */

    .text
    .globl  axpy
    .type   axpy, @function

axpy:
    testq   %rdi, %rdi
    jle     .Lret_only                  # n <= 0: nothing to do

    vbroadcastsd %xmm0, %ymm0           # ymm0 = {a, a, a, a}
                                        # low lane (xmm0) still holds a

    leaq    -8(%rdi), %r8               # r8 = last valid start index for 8-wide blocks
    xorl    %eax, %eax                  # i = 0
    cmpq    %r8, %rax
    jg      .Lrem                       # fewer than 8 elements

.Lloop8:
    vmovupd     (%rsi,%rax,8), %ymm1
    vmovupd     32(%rsi,%rax,8), %ymm2
    vmulpd      %ymm0, %ymm1, %ymm1     # a * x
    vmulpd      %ymm0, %ymm2, %ymm2
    vaddpd      (%rdx,%rax,8), %ymm1, %ymm1   # + y
    vaddpd      32(%rdx,%rax,8), %ymm2, %ymm2
    vmovupd     %ymm1, (%rdx,%rax,8)
    vmovupd     %ymm2, 32(%rdx,%rax,8)
    addq        $8, %rax
    cmpq        %r8, %rax
    jle         .Lloop8

.Lrem:
    cmpq        %rdi, %rax
    jge         .Ldone

.Lscalar:
    vmovsd      (%rsi,%rax,8), %xmm1
    vmulsd      %xmm0, %xmm1, %xmm1     # a * x[i]
    vaddsd      (%rdx,%rax,8), %xmm1, %xmm1   # + y[i]
    vmovsd      %xmm1, (%rdx,%rax,8)
    incq        %rax
    cmpq        %rdi, %rax
    jl          .Lscalar

.Ldone:
    vzeroupper                          # avoid AVX/SSE transition penalties
.Lret_only:
    ret

    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
