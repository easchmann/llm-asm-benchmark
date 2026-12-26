    .text
    .globl scal
    .type scal, @function
scal:
    vzeroupper
.Lloop:
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rdx
    subq    $1, %rdi
    jg      .Lloop
    ret
    .size scal, .-scal
