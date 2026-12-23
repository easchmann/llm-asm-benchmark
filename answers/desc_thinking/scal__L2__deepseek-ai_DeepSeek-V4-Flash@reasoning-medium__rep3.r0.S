/* scal: x = a * x */
    .text
    .globl scal
scal:
    /* Parameters:
       rdi = n (long)
       xmm0 = a (double)
       rsi = x (double*) */

    /* Broadcast scalar a to all 4 double lanes in ymm2 (AVX) */
    vbroadcastsd %xmm0, %ymm2

    movq    %rdi, %rcx          /* rcx = n (counter) */

    /* Main loop: process 4 doubles at a time (AVX2) */
    cmpq    $4, %rcx
    jl      .Ltail              /* if n < 4, skip to tail */

.Lloop4:
    vmovupd (%rsi), %ymm1       /* load 4 doubles from x */
    vmulpd  %ymm2, %ymm1, %ymm1 /* ymm1 = a * ymm1 */
    vmovupd %ymm1, (%rsi)       /* store result back */
    addq    $32, %rsi           /* advance pointer by 4*8 bytes */
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lloop4

    /* Handle remaining 0-3 elements with scalar code */
.Ltail:
    testq   %rcx, %rcx
    jz      .Ldone

.Lloop1:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lloop1

.Ldone:
    vzeroupper                  /* clean up AVX state */
    ret

.size scal, .-scal
.section .note.GNU-stack,"",@progbits
