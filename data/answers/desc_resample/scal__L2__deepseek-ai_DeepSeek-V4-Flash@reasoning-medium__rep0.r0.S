    .text
    .globl scal
    .type scal, @function
scal:
    movq    %rdi, %rcx          # n
    shrq    $2, %rcx            # n/4 : number of 4-element chunks
    vbroadcastsd %xmm0, %ymm1   # ymm1 = [a, a, a, a]
    xorl    %edx, %edx          # i = 0 (index, in 8-byte units)
    testq   %rcx, %rcx
    jz      .Lremainder

.Lloop4:
    vmovupd (%rsi,%rdx,8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rdx,8)
    addq    $4, %rdx
    decq    %rcx
    jnz     .Lloop4

.Lremainder:
    movq    %rdi, %rcx
    andq    $3, %rcx            # n % 4
    jz      .Ldone

.Lloop1:
    movsd   (%rsi,%rdx,8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi,%rdx,8)
    incq    %rdx
    decq    %rcx
    jnz     .Lloop1

.Ldone:
    vzeroupper
    ret
.size scal, .-scal
