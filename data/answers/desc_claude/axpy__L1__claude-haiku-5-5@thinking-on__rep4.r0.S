/* void axpy(long n, double a, const double *x, double *y)
 *
 * y[i] = a * x[i] + y[i] for i = 0 .. n-1
 *
 * Arguments (System V AMD64):
 *   rdi = n
 *   xmm0 = a
 *   rsi = x
 *   rdx = y
 *
 * Uses AVX (VEX-encoded SSE/AVX moves and arithmetic), no FMA, no AVX-512.
 * Multiply and add are separate, so rounding matches a*x[i] + y[i] in C.
 */

    .text
    .globl  axpy
    .type   axpy, @function

axpy:
    testq   %rdi, %rdi
    jle     .Lret                       # n <= 0: nothing to do

    vbroadcastsd %xmm0, %ymm0           # ymm0 = {a, a, a, a}; low 128 bits = {a, a}

    xorl    %eax, %eax                  # i = 0
    leaq    -8(%rdi), %r8               # last valid start index for 8-wide blocks: n - 8
    cmpq    $8, %rdi
    jl      .Lfour

# ---- main loop: 8 doubles per iteration (two ymm vectors) ----
.Lloop8:
    vmulpd      (%rsi,%rax,8), %ymm0, %ymm1
    vmulpd      32(%rsi,%rax,8), %ymm0, %ymm2
    vaddpd      (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd      32(%rdx,%rax,8), %ymm2, %ymm2
    vmovupd     %ymm1, (%rdx,%rax,8)
    vmovupd     %ymm2, 32(%rdx,%rax,8)
    addq        $8, %rax
    cmpq        %r8, %rax
    jle         .Lloop8

# ---- remaining elements: at most 7 ----
.Lfour:
    movq        %rdi, %r9
    subq        %rax, %r9               # r9 = remaining = n - i
    cmpq        $4, %r9
    jl          .Ltwo
    vmulpd      (%rsi,%rax,8), %ymm0, %ymm1
    vaddpd      (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd     %ymm1, (%rdx,%rax,8)
    addq        $4, %rax

.Ltwo:
    movq        %rdi, %r9
    subq        %rax, %r9
    cmpq        $2, %r9
    jl          .Lone
    vmovupd     (%rsi,%rax,8), %xmm1
    vmulpd      %xmm0, %xmm1, %xmm1
    vaddpd      (%rdx,%rax,8), %xmm1, %xmm1
    vmovupd     %xmm1, (%rdx,%rax,8)
    addq        $2, %rax

.Lone:
    cmpq        %rdi, %rax
    jge         .Ldone_vz
    vmovsd      (%rsi,%rax,8), %xmm1
    vmulsd      %xmm0, %xmm1, %xmm1
    vaddsd      (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd      %xmm1, (%rdx,%rax,8)

.Ldone_vz:
    vzeroupper                          # avoid AVX/SSE transition penalties on return
.Lret:
    ret

    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
