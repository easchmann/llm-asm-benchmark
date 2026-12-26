/* void scal(long n, double a, double *x)
 * System V x86-64: n -> %rdi, a -> %xmm0, x -> %rsi
 * Computes x[i] = a * x[i] for i in [0, n)
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    /* Broadcast scalar multiplier a to all lanes of %ymm0.
       %xmm0 still holds a for the scalar tail. */
    vbroadcastsd %xmm0, %ymm0

    /* Main loop: process 4 doubles per iteration with AVX. */
.Lloop4:
    cmpq    $4, %rdi
    jl      .Lloop2
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    subq    $4, %rdi
    jmp     .Lloop4

    /* Tail loop: process 2 doubles per iteration with SSE. */
.Lloop2:
    cmpq    $2, %rdi
    jl      .Lloop1
    vmovupd (%rsi), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, (%rsi)
    addq    $16, %rsi
    subq    $2, %rdi

    /* Final tail: one leftover double. */
.Lloop1:
    testq   %rdi, %rdi
    je      .Ldone
    vmulsd  (%rsi), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi)

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal
