    .text
    .globl scal
    .type scal, @function
scal:
    vxorpd  %ymm1, %ymm1, %ymm1
    vpermilpd $0x00, %xmm0, %xmm0
    vinsertf128 $0x01, %xmm0, %ymm1, %ymm1
.Lloop:
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %rsi
    jg      .Lloop
    vzeroupper
    ret
    .size scal, .-scal
