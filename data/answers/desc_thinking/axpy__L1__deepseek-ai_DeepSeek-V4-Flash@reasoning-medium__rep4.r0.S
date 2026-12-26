/* axpy: y[i] = a * x[i] + y[i] for i = 0 .. n-1 */
.text
.globl axpy
axpy:
    /* System V calling convention:
       rdi = n, xmm0 = a, rsi = x, rdx = y */

    /* Broadcast scalar a into both 64-bit lanes of xmm1 */
    movq    %xmm0, %xmm1          /* xmm1 = { a, 0 } */
    movlhps %xmm0, %xmm1          /* xmm1 = { a, a } */

    /* number of 2-element chunks = n / 2 */
    movq    %rdi, %rcx
    shrq    $1, %rcx
    jz      .Lscalar_tail         /* if n < 2, go to scalar part */

.Lloop:
    /* process 2 doubles at a time (unaligned) */
    movupd  (%rsi), %xmm2         /* load 2 x's */
    movupd  (%rdx), %xmm3         /* load 2 y's */
    mulpd   %xmm1, %xmm2          /* xmm2 = a * x[i] (2 doubles) */
    addpd   %xmm2, %xmm3          /* xmm3 = a*x[i] + y[i] */
    movupd  %xmm3, (%rdx)         /* store result back */

    addq    $16, %rsi             /* advance x by 2 doubles */
    addq    $16, %rdx             /* advance y by 2 doubles */
    decq    %rcx
    jnz     .Lloop

.Lscalar_tail:
    /* check if n is odd */
    testq   $1, %rdi
    jz      .Ldone

    /* process one remaining element */
    movsd   (%rsi), %xmm2         /* load x[n-1] */
    mulsd   %xmm0, %xmm2          /* multiply by a */
    movsd   (%rdx), %xmm3         /* load y[n-1] */
    addsd   %xmm2, %xmm3          /* add */
    movsd   %xmm3, (%rdx)         /* store y[n-1] */

.Ldone:
    ret
