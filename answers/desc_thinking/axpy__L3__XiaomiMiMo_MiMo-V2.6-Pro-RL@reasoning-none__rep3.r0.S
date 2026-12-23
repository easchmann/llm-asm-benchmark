    .text
    .globl axpy
    .type axpy, @function
axpy:
    /* System V AMD64 ABI:
     *   rdi = long n
     *   xmm0 = double a
     *   rsi = const double *x
     *   rdx = double *y
     */

    /* Broadcast 'a' across all four lanes of ymm0 */
    vbroadcastsd ymm0, xmm0

    cmpq $4, %rdi
    jl .Ltail

    /* Prepare loop counter: number of 4-element chunks */
    movq %rdi, %rcx
    shrq $2, %rcx

.Lloop4:
    vmovupd ymm1, (%rsi)        /* ymm1 = x[i..i+3] */
    vmovupd ymm2, (%rdx)        /* ymm2 = y[i..i+3] */
    vmulpd ymm3, ymm1, ymm0     /* ymm3 = a * x */
    vaddpd ymm2, ymm2, ymm3     /* ymm2 = y + a * x */
    vmovupd (%rdx), ymm2        /* store result */

    addq $32, %rsi
    addq $32, %rdx
    decq %rcx
    jnz .Lloop4

    /* Handle remaining elements: n mod 4 */
    andq $3, %rdi
    jz .Ldone

.Ltail:
    /* Scalar tail loop for n < 4 or n mod 4 remaining elements */
.Ltail_loop:
    vmovsd xmm1, (%rsi)         /* xmm1 = x[i] */
    vmovsd xmm2, (%rdx)         /* xmm2 = y[i] */
    vmulsd xmm3, xmm1, xmm0     /* xmm3 = a * x[i] */
    vaddsd xmm2, xmm2, xmm3     /* xmm2 = y[i] + a * x[i] */
    vmovsd (%rdx), xmm2         /* store result */

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Ltail_loop

.Ldone:
    /* Zero upper 128 bits of ymm registers to avoid AVX-SSE transition penalties */
    vzeroupper
    ret

    .size axpy, .-axpy
