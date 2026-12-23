    .text
    .globl sort8
    .type sort8, @function

    .data
    .align 32
p4_sw1:
    .quad 0, -1, 0, -1
p4_sw2:
    .quad -1, 0, -1, 0
p4_bl:
    .quad -1, 0, -1, 0
p5_sw1:
    .quad -1, 0, 0, -1
p5_sw2:
    .quad 0, -1, -1, 0
p5_bl:
    .quad 0, -1, 0, -1
p7_sw1:
    .quad -1, -1, -1, 0
p7_sw2:
    .quad 0, -1, -1, -1
p7_bl:
    .quad 0, -1, -1, -1
p8_sw1:
    .quad -1, -1, -1, -1
p8_sw2:
    .quad -1, -1, -1, -1
p8_bl:
    .quad -1, -1, -1, -1
p9_sw1:
    .quad -1, -1, -1, -1
p9_sw2:
    .quad -1, -1, -1, -1
p9_bl:
    .quad -1, -1, -1, -1

    .text

sort8:
    testq   %rdi, %rdi
    jle     .Lend
    cmpq    $8, %rdi
    je      .Lone

    leaq    -64(%rsi, %rdi, 8), %rsi
    movq    %rdi, %rdx

.Lloop:
    vmovdqu (%rsi), %ymm1
    subq    $64, %rsi

    vpermq  $0x4E, %ymm1, %ymm2
    vpcmpgtq %ymm1, %ymm2, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm3
    vblendvpd %ymm3, %ymm1, %ymm2, %ymm1

    vpermq  $0x4E, %ymm1, %ymm2
    vpcmpgtq %ymm1, %ymm2, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm3
    vblendvpd %ymm3, %ymm1, %ymm2, %ymm1

    vpermq  $0x0C, %ymm1, %ymm2
    vpermq  $0x38, %ymm1, %ymm3
    vpcmpgtq %ymm2, %ymm3, %ymm4
    vblendvpd %ymm4, %ymm3, %ymm2, %ymm5
    vblendvpd %ymm4, %ymm2, %ymm3, %ymm2

    vmovdqa ymm1, %ymm0
    vblendps $0xF0, %ymm5, %ymm2, %ymm1

    vmovdqa %ymm0, %ymm3
    vpermq  $0x4E, %ymm3, %ymm2
    vpcmpgtq %ymm2, %ymm3, %ymm4
    vblendvpd %ymm4, %ymm2, %ymm3, %ymm0

    vmovdqa %ymm1, %ymm3
    vpermq  $0x4E, %ymm3, %ymm2
    vpcmpgtq %ymm2, %ymm3, %ymm4
    vblendvpd %ymm4, %ymm2, %ymm3, %ymm1

    vmovdqa %ymm1, %ymm3
    vpermq  $0x1B, %ymm3, %ymm2
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vblendvpd %ymm4, %ymm3, %ymm2, %ymm3
    vblendvpd %ymm4, %ymm2, %ymm3, %ymm2

    vmovdqa %ymm1, %ymm3
    vpermq  $0x1B, %ymm3, %ymm2
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vblendvpd %ymm4, %ymm3, %ymm2, %ymm0

    vmovdqa %ymm1, %ymm3
    vpermq  $0x1B, %ymm3, %ymm2
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vblendvpd %ymm4, %ymm3, %ymm2, %ymm3

    vmovdqa %ymm3, %ymm2
    vpermq  $0x4E, %ymm3, %ymm4
    vpcmpgtq %ymm3, %ymm4, %ymm5
    vblendvpd %ymm5, %ymm3, %ymm4, %ymm3

    vmovdqa %ymm2, %ymm4
    vpermq  $0x4E, %ymm4, %ymm5
    vpcmpgtq %ymm4, %ymm5, %ymm6
    vblendvpd %ymm6, %ymm4, %ymm5, %ymm2

    vpermq  $0x4E, %ymm2, %ymm3
    vpcmpgtq %ymm2, %ymm3, %ymm4
    vblendvpd %ymm4, %ymm2, %ymm3, %ymm2

    vpermq  $0x4E, %ymm3, %ymm2
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vblendvpd %ymm4, %ymm3, %ymm2, %ymm3

    vpermq  $0x4E, %ymm2, %ymm4
    vpcmpgtq %ymm2, %ymm4, %ymm5
    vblendvpd %ymm5, %ymm2, %ymm4, %ymm2

    vpermq  $0x4E, %ymm4, %ymm2
    vpcmpgtq %ymm4, %ymm2, %ymm5
    vblendvpd %ymm5, %ymm4, %ymm2, %ymm4

    subq    $64, %rsi
    vmovdqu %ymm2, 32(%rsi)

    subq    $8, %rdx
    ja      .Lloop

    vmovdqa %ymm2, %ymm0

.Ltail:
    vmovdqu %ymm0, 32(%rsi)
    
.Lend:
    vzeroupper
    ret

.Lone:
    vmovdqu (%rsi), %ymm1
    subq    $64, %rsi

    vpermq  $0x4E, %ymm1, %ymm2
    vpcmpgtq %ymm1, %ymm2, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm3
    vblendvpd %ymm3, %ymm1, %ymm2, %ymm1

    vpermq  $0x4E, %ymm1, %ymm2
    vpcmpgtq %ymm1, %ymm2, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm3
    vblendvpd %ymm3, %ymm1, %ymm2, %ymm1

    vpermq  $0x0C, %ymm1, %ymm2
    vpermq  $0x38, %ymm1, %ymm3
    vpcmpgtq %ymm2, %ymm3, %ymm4
    vblendvpd %ymm4, %ymm3, %ymm2, %ymm5
    vblendvpd %ymm4, %ymm2, %ymm3, %ymm2

    vmovdqa ymm1, %ymm0
    vblendps $0xF0, %ymm5, %ymm2, %ymm1

    vmovdqa %ymm0, %ymm3
    vpermq  $0x4E, %ymm3, %ymm2
    vpcmpgtq %ymm2, %ymm3, %ymm4
    vblendvpd %ymm4, %ymm2, %ymm3, %ymm0

    vmovdq  %ymm0, (%rsi)
    
    vzeroupper
    ret
