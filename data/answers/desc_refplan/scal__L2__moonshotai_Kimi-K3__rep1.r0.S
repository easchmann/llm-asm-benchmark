/* void scal(long n, double a, double *x)
 *
 * Computes x = a * x in place.
 * System V AMD64 ABI: n = rdi, a = xmm0, x = rsi.
 * Uses AVX (4 doubles per vector) with a scalar tail.
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    vbroadcastsd %xmm0, %ymm0         /* ymm0 = {a, a, a, a} */

    movq    %rdi, %rax
    andq    $-4, %rax                 /* rax = n & -4: end of vector part */
    xorq    %rcx, %rcx                /* i = 0 */

    /* Vector loop: process x[i..i+3], i < n & -4 */
.Lvec_loop:
    cmpq    %rax, %rcx
    jge     .Ltail_loop
    vmovupd (%rsi,%rcx,8), %ymm1      /* load x[i..i+3] */
    vmulpd  %ymm1, %ymm0, %ymm1       /* multiply by a */
    vmovupd %ymm1, (%rsi,%rcx,8)      /* store back */
    addq    $4, %rcx
    jmp     .Lvec_loop

    /* Scalar tail: remaining n % 4 elements */
.Ltail_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1      /* load x[i] */
    vmulsd  %xmm1, %xmm0, %xmm1       /* multiply by a */
    vmovsd  %xmm1, (%rsi,%rcx,8)      /* store back */
    addq    $1, %rcx
    jmp     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
