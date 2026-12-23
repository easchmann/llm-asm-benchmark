/* void axpy(long n, double a, const double *x, double *y)
 *
 * y[i] = a * x[i] + y[i]  for i in [0, n)
 *
 * System V AMD64 ABI:
 *   n  -> %rdi
 *   a  -> %xmm0 (low double)
 *   x  -> %rsi
 *   y  -> %rdx
 *
 * Uses AVX (256-bit vmulpd/vaddpd, unaligned loads/stores) for the bulk,
 * one optional 4-wide block, and an SSE2 scalar tail. Multiply and add are
 * kept separate (no FMA) so rounding matches a == a*x + y in plain C.
 */

    .text
    .globl axpy
    .type  axpy, @function

axpy:
    vbroadcastsd %xmm0, %ymm1          # ymm1 = {a, a, a, a}

    movq   %rdi, %r8
    andq   $-8, %r8                    # r8 = n rounded down to a multiple of 8
    xorl   %ecx, %ecx                  # i = 0
    cmpq   %r8, %rcx
    jge    .Lrem4

    # Main loop: 8 elements per iteration
.Lloop8:
    vmovupd      (%rsi,%rcx,8), %ymm2
    vmovupd    32(%rsi,%rcx,8), %ymm3
    vmulpd       %ymm1, %ymm2, %ymm2   # a * x[i..i+3]
    vmulpd       %ymm1, %ymm3, %ymm3   # a * x[i+4..i+7]
    vaddpd       (%rdx,%rcx,8), %ymm2, %ymm2   # + y[i..i+3]
    vaddpd     32(%rdx,%rcx,8), %ymm3, %ymm3   # + y[i+4..i+7]
    vmovupd      %ymm2,   (%rdx,%rcx,8)
    vmovupd      %ymm3, 32(%rdx,%rcx,8)
    addq   $8, %rcx
    cmpq   %r8, %rcx
    jl     .Lloop8

    # At most one remaining block of 4 elements
.Lrem4:
    movq   %rdi, %r9
    subq   %rcx, %r9                   # r9 = remaining elements
    cmpq   $4, %r9
    jl     .Ltail
    vmovupd      (%rsi,%rcx,8), %ymm2
    vmulpd       %ymm1, %ymm2, %ymm2
    vaddpd       (%rdx,%rcx,8), %ymm2, %ymm2
    vmovupd      %ymm2, (%rdx,%rcx,8)
    addq   $4, %rcx

    # Scalar tail (0..3 elements), SSE2
.Ltail:
    vzeroupper                         # leave AVX state before SSE code
    cmpq   %rdi, %rcx
    jge    .Ldone
.Lscalar:
    movsd        (%rsi,%rcx,8), %xmm2
    mulsd        %xmm0, %xmm2          # a * x[i]
    addsd        (%rdx,%rcx,8), %xmm2  # + y[i]
    movsd        %xmm2, (%rdx,%rcx,8)
    incq   %rcx
    cmpq   %rdi, %rcx
    jl     .Lscalar

.Ldone:
    ret

    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
