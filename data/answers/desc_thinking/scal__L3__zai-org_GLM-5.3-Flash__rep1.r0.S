/* void scal(long n, double a, double *x)
 * Multiplies each element of x (n doubles) by a, in place.
 * System V AMD64: n -> rdi, a -> xmm0, x -> rsi
 */
    .text
    .globl scal
    .type  scal, @function
    .align 16
scal:
    /* Broadcast the scalar a to all lanes of %ymm15 (4 doubles per vector). */
    vbroadcastsd %xmm0, %ymm15

    /* Split n into a vector loop count and a scalar tail count. */
    movq    %rdi, %rax          /* rax = n                          */
    andq    $3,   %rdi          /* rdi = n & 3  (tail element count) */
    shrq    $2,   %rax          /* rax = n >> 2 (vector block count) */

    /* Vector loop: process 4 doubles at a time with AVX. */
    testq   %rax, %rax
    je      .Ltail
.Lvec_loop:
    vmulpd  (%rsi), %ymm15, %ymm0
    vmovapd %ymm0, (%rsi)
    addq    $32,  %rsi
    decq    %rax
    jne     .Lvec_loop

    /* Scalar tail: handle the remaining n % 4 elements one by one. */
.Ltail:
    testq   %rdi, %rdi
    je      .Ldone
.Ltail_loop:
    vmulpd  (%rsi), %xmm15, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8,   %rsi
    decq    %rdi
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
