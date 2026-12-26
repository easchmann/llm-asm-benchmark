    .text
    .globl sort8
    .type sort8, @function

    .data
    .align 32
    p1_sw:
        .quad 0x0705060403010200
        .quad 0x0201000306050407
    p3_sw:
        .quad 0x0207060503010004
        .quad 0x0403020100070605
    p3_bl:
        .quad 0
        .quad -1
    p5_sw:
        .quad 0x0706050403020100
        .quad 0x0302010006050407

    .text
sort8:
    testq   %rdi, %rdi
    jle     .Lend
    cmpq    $8, %rdi
    je      .Lone
    
    vmovdqu (%rsi), %ymm0
    addq    $8, %rsi
    vmovdqu (%rsi), %ymm1
    addq    $8, %rsi
    subq    $8, %rdi
    cmpq    $8, %rdi
    je      .Ltail_ymm0

.Lloop:
    // --- Sort YMM0 ---
    vpermq  $0x4E, %ymm0, %ymm2
    vpminq  %ymm2, %ymm0, %ymm3
    vpmaxq  %ymm2, %ymm0, %ymm0
    vmovdqa %ymm3, %ymm0
    vpermq  $0x4E, %ymm0, %ymm2
    vpminq  %ymm2, %ymm0, %ymm3
    vpmaxq  %ymm2, %ymm0, %ymm0
    vblendps $0xF0, %ymm3, %ymm0, %ymm0 
    
    // Simple Bitonic5 on YMM0
    vpermq  $0x4E, %ymm0, %ymm2
    vpminq  %ymm2, %ymm0, %ymm3
    vpmaxq  %ymm2, %ymm0, %ymm0
    vpermq  $0x1B, %ymm3, %ymm2
    vpminq  %ymm2, %ymm3, %ymm3
    vpmaxq  %ymm2, %ymm3, %ymm3
    vblendps $0x0F, %ymm3, %ymm0, %ymm0
    vmovdqu %ymm0, (%rsi)

    // --- Sort YMM1 ---
    vpermq  $0x4E, %ymm1, %ymm2
    vpminq  %ymm2, %ymm1, %ymm3
    vpmaxq  %ymm2, %ymm1, %ymm1
    vmovdqa %ymm3, %ymm1
    vpermq  $0x4E, %ymm1, %ymm2
    vpminq  %ymm2, %ymm1, %ymm3
    vpmaxq  %ymm2, %ymm1, %ymm1
    vblendps $0xF0, %ymm3, %ymm1, %ymm1

    // Simple Bitonic5 on YMM1
    vpermq  $0x4E, %ymm1, %ymm2
    vpminq  %ymm2, %ymm1, %ymm3
    vpmaxq  %ymm2, %ymm1, %ymm1
    vpermq  $0x1B, %ymm3, %ymm2
    vpminq  %ymm2, %ymm3, %ymm3
    vpmaxq  %ymm2, %ymm3, %ymm3
    vblendps $0x0F, %ymm3, %ymm1, %ymm1
    vmovdqu %ymm1, 32(%rsi)

    vmovdqa %ymm1, %ymm0
    addq    $64, %rsi
    subq    $16, %rdi
    cmpq    $8, %rdi
    ja      .Lloop
    
    testq   %rdi, %rdi
    js      .Lend

.Ltail_ymm0:
    vmovdqu %ymm0, (%rsi)
    
.Lend:
    vzeroupper
    ret

.Lone:
    vzeroupper
    ret
