/* void axpy(long n, double a, const double *x, double *y)
 *
 * Computes y[i] = a * x[i] + y[i] for i in [0, n).
 *
 * System V AMD64 calling convention:
 *   rdi  = n
 *   xmm0 = a
 *   rsi  = x
 *   rdx  = y
 *
 * Strategy: main loop processes 16 doubles per iteration using 4 AVX
 * YMM registers (4 doubles each), unaligned loads/stores so no
 * alignment can be assumed. The remaining 0-15 elements are handled
 * by a scalar tail loop.
 */

    .text
    .globl axpy
    .type axpy, @function

axpy:
    /* Broadcast the scalar multiplier a into all lanes of %ymm1.
       The low 128 bits (%xmm1) also hold 'a' for the scalar tail. */
    vbroadcastsd %xmm0, %ymm1

    /* i = 0 */
    xorl    %eax, %eax

    /* If n < 16, skip the vector loop entirely and go to the tail. */
    cmpq    $16, %rdi
    jb      .Ltail

.Lvec_loop:
    /* Load 16 doubles from x (4 x 256-bit vectors). */
    vmovupd    0(%rsi,%rax,8),  %ymm2
    vmovupd    32(%rsi,%rax,8), %ymm3
    vmovupd    64(%rsi,%rax,8), %ymm4
    vmovupd    96(%rsi,%rax,8), %ymm5

    /* ymm = a * x  */
    vmulpd     %ymm1, %ymm2, %ymm2
    vmulpd     %ymm1, %ymm3, %ymm3
    vmulpd     %ymm1, %ymm4, %ymm4
    vmulpd     %ymm1, %ymm5, %ymm5

    /* ymm += y  (read-modify-write in place) */
    vaddpd     0(%rdx,%rax,8),  %ymm2, %ymm2
    vaddpd     32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd     64(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd     96(%rdx,%rax,8), %ymm5, %ymm5

    /* Store the 16 results back to y. */
    vmovupd    %ymm2, 0(%rdx,%rax,8)
    vmovupd    %ymm3, 32(%rdx,%rax,8)
    vmovupd    %ymm4, 64(%rdx,%rax,8)
    vmovupd    %ymm5, 96(%rdx,%rax,8)

    addq    $16, %rax
    leaq    -16(%rdi), %r10          /* r10 = n - 16 */
    cmpq    %r10, %rax
    jle     .Lvec_loop               /* continue while i <= n - 16,
                                        i.e. a full 16-wide block remains */

.Ltail:
    /* Scalar loop over the remaining n - i elements. */
    cmpq    %rdi, %rax
    jae     .Ldone

    vmovsd    (%rsi,%rax,8), %xmm2        /* t = x[i]        */
    vmulsd    %xmm1, %xmm2, %xmm2         /* t = a * x[i]    */
    vaddsd    (%rdx,%rax,8), %xmm2, %xmm2 /* t += y[i]       */
    vmovsd    %xmm2, (%rdx,%rax,8)        /* y[i] = t        */

    incq    %rax
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
