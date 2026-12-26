.globl scal
.text
.p2align 4
scal:
    testq   %rdi, %rdi
    jz      .Ldone

    vbroadcastsd %xmm0, %ymm1      /* broadcast a into all 4 lanes */

    movq    %rdi, %rax
    shrq    $2, %rax               /* rax = n / 4 */
    movq    %rdi, %rcx
    andq    $3, %rcx                /* rcx = n % 4 */

    testq   %rax, %rax
    jz      .Lremainder

.Lmain_loop:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq    $32, %rsi
    decq    %rax
    jnz     .Lmain_loop

.Lremainder:
    testq   %rcx, %rcx
    jz      .Ldone

.Lrem_loop:
    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lrem_loop

.Ldone:
    vzeroupper
    ret
