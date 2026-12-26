/* scal: x[i] = a * x[i] for i in [0, n) */
    .text
    .globl  scal
    .type   scal, @function
scal:
    testq   %rdi, %rdi
    jle     .Lend               /* if n <= 0, return */
    vbroadcastsd %xmm0, %ymm1   /* ymm1 = a repeated 4 times */
    movq    %rdi, %rcx          /* rcx = n */

.Lloop4:
    cmpq    $4, %rcx
    jl      .Ltail              /* if fewer than 4 elements left */
    vmovupd (%rsi), %ymm2       /* load 4 doubles */
    vmulpd  %ymm1, %ymm2, %ymm2 /* multiply by a */
    vmovupd %ymm2, (%rsi)       /* store back */
    addq    $32, %rsi           /* advance 4 doubles */
    subq    $4, %rcx
    jmp     .Lloop4

.Ltail:
    testq   %rcx, %rcx
    jz      .Lend
.Lscalar:
    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2        /* xmm0 still contains a */
    movsd   %xmm2, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar

.Lend:
    vzeroupper
    ret
    .size   scal, .-scal
