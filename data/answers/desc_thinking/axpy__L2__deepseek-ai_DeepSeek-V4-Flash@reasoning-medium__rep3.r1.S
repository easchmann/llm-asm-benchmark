/* axpy: y = a * x + y */
    .text
    .globl axpy
    .type axpy, @function

axpy:
    /* System V: rdi = n, xmm0 = a, rsi = x, rdx = y */
    movq %rdi, %rcx          /* rcx = n */
    movq %rdi, %r8           /* r8  = n */

    vbroadcastsd %xmm0, %ymm2   /* ymm2 = {a, a, a, a} */

    shrq $2, %rcx            /* rcx = n/4 (vector count) */
    andq $3, %r8             /* r8  = n%4 (scalar remainder) */

    testq %rcx, %rcx
    jz .Ltail                /* if no full 4-element groups, go to scalar part */

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm0    /* load 4 x[i] */
    vmovupd (%rdx), %ymm1    /* load 4 y[i] */
    vmulpd %ymm2, %ymm0, %ymm0   /* ymm0 = a * x[i] */
    vaddpd %ymm1, %ymm0, %ymm0   /* ymm0 += y[i] */
    vmovupd %ymm0, (%rdx)    /* store back to y */
    addq $32, %rsi
    addq $32, %rdx
    decq %rcx
    jnz .Lvector_loop

.Ltail:
    testq %r8, %r8
    jz .Ldone

    .p2align 4
.Lscalar_loop:
    movsd (%rsi), %xmm1      /* load x[i] */
    movsd (%rdx), %xmm3      /* load y[i] */
    mulsd %xmm2, %xmm1       /* xmm1 = a * x[i] */
    addsd %xmm3, %xmm1       /* xmm1 += y[i] */
    movsd %xmm1, (%rdx)      /* store back to y */
    addq $8, %rsi
    addq $8, %rdx
    decq %r8
    jnz .Lscalar_loop

.Ldone:
    vzeroupper               /* return to SSE cleanly */
    ret
    .size axpy, .-axpy
