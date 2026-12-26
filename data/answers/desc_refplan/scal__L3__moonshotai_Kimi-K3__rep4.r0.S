/* void scal(long n, double a, double *x)
 *
 * System V: n in rdi, a in xmm0, x in rsi.
 * Multiplies every x[i] by a, in place.
 * AVX (256-bit, 4 doubles per vector), scalar VEX tail.
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    vbroadcastsd    %xmm0, %ymm0        /* ymm0 = {a, a, a, a} */

    movq    %rdi, %rax                  /* rax = n & -4: end of vector part */
    andq    $-4, %rax
    xorq    %rcx, %rcx                  /* i = 0 */

.Lvec_loop:
    cmpq    %rax, %rcx                  /* while (i < n & -4) */
    jae     .Ltail_loop
    vmovupd (%rsi,%rcx,8), %ymm1        /* load  x[i..i+3] */
    vmulpd  %ymm0, %ymm1, %ymm1         /*       x[i..i+3] * a */
    vmovupd %ymm1, (%rsi,%rcx,8)        /* store x[i..i+3] */
    addq    $4, %rcx
    jmp     .Lvec_loop

.Ltail_loop:
    cmpq    %rdi, %rcx                  /* while (i < n) */
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1        /* load  x[i] */
    vmulsd  %xmm0, %xmm1, %xmm1         /*       x[i] * a */
    vmovsd  %xmm1, (%rsi,%rcx,8)        /* store x[i] */
    incq    %rcx
    jmp     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal

    .section    .note.GNU-stack,"",@progbits
