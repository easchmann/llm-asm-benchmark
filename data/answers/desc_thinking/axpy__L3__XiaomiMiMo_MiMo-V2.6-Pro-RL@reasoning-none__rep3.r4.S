    .text
    .globl axpy
    .type axpy, @function
axpy:
    /* SysV: n in rdi, a in xmm0, x in rsi, y in rdx */
    movq    %rdi, %rcx          /* rcx = n (loop counter) */
    vbroadcastsd %xmm0, %ymm0   /* broadcast a into all 4 lanes of ymm0 */

    cmpq    $4, %rcx
    jl      .Lscalar

.Lvector:
    vmovupd (%rsi), %ymm1       /* load 4 doubles from x */
    vmovupd (%rdx), %ymm2       /* load 4 doubles from y */
    vfmadd231pd %ymm2, %ymm0, %ymm1  /* ymm1 = ymm2 + a*ymm1 */
    vmovupd %ymm1, (%rdx)       /* store result back to y */
    addq    $32, %rsi           /* advance x pointer */
    addq    $32, %rdx           /* advance y pointer */
    subq    $4, %rcx            /* decrement counter */
    cmpq    $4, %rcx
    jge     .Lvector

.Lscalar:
    testq   %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1       /* load x[i] */
    vmovsd  (%rdx), %xmm2       /* load y[i] */
    vfmadd231sd %xmm2, %xmm0, %xmm1  /* xmm1 = xmm2 + a*xmm1 */
    vmovsd  %xmm1, (%rdx)       /* store result */
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack, "", @progbits
