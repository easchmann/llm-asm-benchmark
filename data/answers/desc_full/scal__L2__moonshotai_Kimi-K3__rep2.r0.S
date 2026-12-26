/* void scal(long n, double a, double *x)
 *
 *   rdi = n   (n >= 1)
 *   xmm0 = a
 *   rsi = x   (n doubles, updated in place)
 *
 * Computes x = a * x using 256-bit AVX when possible,
 * with a scalar SSE tail for the remaining 0-3 elements.
 */
    .text
    .p2align 4
    .globl  scal
    .type   scal, @function
scal:
    vbroadcastsd    %xmm0, %ymm1        # ymm1 = { a, a, a, a }

    movq    %rdi, %rcx
    shrq    $2, %rcx                    # rcx = number of 4-element blocks
    je      .Ltail

    .p2align 4
.Lloop4:                                # process 4 doubles per iteration
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jne     .Lloop4

.Ltail:
    andq    $3, %rdi                    # remaining elements (0..3)
    je      .Ldone

    .p2align 4
.Lloop1:                                # scalar remainder
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jne     .Lloop1

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
