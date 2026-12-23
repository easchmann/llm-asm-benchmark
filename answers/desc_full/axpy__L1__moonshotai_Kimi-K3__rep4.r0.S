/* void axpy(long n, double a, const double *x, double *y)
 *
 *   n -> %rdi
 *   a -> %xmm0
 *   x -> %rsi
 *   y -> %rdx
 *
 * Computes y[i] = a * x[i] + y[i] for i in [0, n).
 * Uses AVX (4 doubles per vector), unaligned accesses,
 * main loop unrolled by 16 elements.
 */

    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm1      /* ymm1 = {a, a, a, a} */

    xorl %eax, %eax                /* i = 0 */

    /* Round n down to a multiple of 16 for the unrolled main loop. */
    movq %rdi, %r8
    andq $-16, %r8
    jmp .Lcheck16

    .p2align 4
.Lloop16:
    vmovupd   (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmovupd 64(%rsi,%rax,8), %ymm4
    vmovupd 96(%rsi,%rax,8), %ymm5

    vmulpd %ymm1, %ymm2, %ymm2
    vmulpd %ymm1, %ymm3, %ymm3
    vmulpd %ymm1, %ymm4, %ymm4
    vmulpd %ymm1, %ymm5, %ymm5

    vaddpd   (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd 32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd 64(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd 96(%rdx,%rax,8), %ymm5, %ymm5

    vmovupd %ymm2,   (%rdx,%rax,8)
    vmovupd %ymm3, 32(%rdx,%rax,8)
    vmovupd %ymm4, 64(%rdx,%rax,8)
    vmovupd %ymm5, 96(%rdx,%rax,8)

    addq $16, %rax
.Lcheck16:
    cmpq %r8, %rax
    jb .Lloop16

    /* Handle remaining full blocks of 4 elements. */
    movq %rdi, %r9
    andq $-4, %r9
    jmp .Lcheck4

    .p2align 4
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)

    addq $4, %rax
.Lcheck4:
    cmpq %r9, %rax
    jb .Lloop4

    /* Scalar cleanup for the final 0-3 elements. */
    jmp .Lcheck1

.Lloop1:
    vmovsd (%rsi,%rax,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%rdx,%rax,8)

    incq %rax
.Lcheck1:
    cmpq %rdi, %rax
    jb .Lloop1

    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
