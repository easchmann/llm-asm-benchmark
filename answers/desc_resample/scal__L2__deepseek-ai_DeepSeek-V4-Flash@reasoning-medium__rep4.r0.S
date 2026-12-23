/* scal: x = a * x, vector length n */
    .text
    .globl scal
    .type scal, @function
scal:
    vbroadcastsd %xmm0, %ymm0     /* broadcast scalar a into all 4 doubles */

    movq    %rdi, %rax            /* rax = n */
    shrq    $2, %rax              /* rax = n / 4 (number of 4‑element blocks) */
    movq    %rdi, %rdx
    andq    $3, %rdx              /* rdx = n % 4 (remainder) */

    testq   %rax, %rax
    je      .Lremainder

    movq    %rax, %rcx            /* loop counter for blocks */
.Lblock_loop:
    vmovupd (%rsi), %ymm1         /* load 4 doubles */
    vmulpd  %ymm0, %ymm1, %ymm1   /* multiply by a */
    vmovupd %ymm1, (%rsi)         /* store back */
    addq    $32, %rsi             /* advance pointer by 4 doubles */
    decq    %rcx
    jne     .Lblock_loop

.Lremainder:
    testq   %rdx, %rdx
    je      .Ldone
    movq    %rdx, %rcx            /* loop counter for remaining elements */
.Lrem_loop:
    movsd   (%rsi), %xmm1         /* load one double */
    mulsd   %xmm0, %xmm1          /* multiply by a (low 64 bits of xmm0) */
    movsd   %xmm1, (%rsi)         /* store back */
    addq    $8, %rsi
    decq    %rcx
    jne     .Lrem_loop

.Ldone:
    vzeroupper                     /* clear upper parts of YMM registers */
    ret
    .size scal, .-scal
