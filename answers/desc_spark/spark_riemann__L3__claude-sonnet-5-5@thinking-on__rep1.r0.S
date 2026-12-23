    .text
    .globl spark_riemann
    .type spark_riemann, @function

    .macro side ptr, uo, fo, cm, cp
    movsd   0(\ptr), %xmm1
    movsd   8(\ptr), %xmm2
    movsd   16(\ptr), %xmm3
    movsd   24(\ptr), %xmm4
    movsd   32(\ptr), %xmm5
    movsd   40(\ptr), %xmm6
    mulsd   %xmm5, %xmm6
    divsd   %xmm1, %xmm6
    sqrtsd  %xmm6, %xmm6
    movapd  %xmm2, \cm
    subsd   %xmm6, \cm
    movapd  %xmm2, \cp
    addsd   %xmm6, \cp
    movapd  %xmm2, %xmm7
    mulsd   %xmm2, %xmm7
    movapd  %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm7
    movapd  %xmm4, %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm7
    mulsd   %xmm14, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   48(\ptr), %xmm7
    movsd   %xmm1, (\uo+0)(%rsp)
    movsd   %xmm7, (\uo+32)(%rsp)
    movapd  %xmm1, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, (\uo+8)(%rsp)
    movsd   %xmm6, (\fo+0)(%rsp)
    movapd  %xmm1, %xmm8
    mulsd   %xmm3, %xmm8
    movsd   %xmm8, (\uo+16)(%rsp)
    movapd  %xmm1, %xmm9
    mulsd   %xmm4, %xmm9
    movsd   %xmm9, (\uo+24)(%rsp)
    movapd  %xmm6, %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm5, %xmm1
    movsd   %xmm1, (\fo+8)(%rsp)
    mulsd   %xmm6, %xmm3
    movsd   %xmm3, (\fo+16)(%rsp)
    mulsd   %xmm6, %xmm4
    movsd   %xmm4, (\fo+24)(%rsp)
    addsd   %xmm5, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, (\fo+32)(%rsp)
    .endm

    .macro cpf k, base
    movsd   (\base+8*\k)(%rsp), %xmm1
    movsd   %xmm1, (8*\k)(%r9)
    .endm

    .macro cpall base
    cpf 0, \base
    cpf 1, \base
    cpf 2, \base
    cpf 3, \base
    cpf 4, \base
    .endm

    .macro hlle k
    movsd   (-80+8*\k)(%rsp), %xmm1
    mulsd   %xmm9, %xmm1
    movsd   (-160+8*\k)(%rsp), %xmm2
    mulsd   %xmm8, %xmm2
    subsd   %xmm2, %xmm1
    movsd   (-120+8*\k)(%rsp), %xmm2
    subsd   (-40+8*\k)(%rsp), %xmm2
    mulsd   %xmm10, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm11, %xmm1
    movsd   %xmm1, (8*\k)(%r9)
    .endm

    .macro fin k
    subsd   (8*\k)(%rsi), %xmm7
    mulsd   %xmm4, %xmm7
    addsd   (8*\k)(%rdx), %xmm7
    movsd   %xmm7, (8*\k)(%r9)
    .endm

    .macro chk mem
    movsd   \mem, %xmm1
    ucomisd %xmm0, %xmm1
    jae     1f
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lzero
1:
    .endm

spark_riemann:
    movq    %rdx, %r10
    leaq    56(%rsi), %r11
    leaq    1(%rdi), %rdi
    xorpd   %xmm15, %xmm15
    movsd   .Lhalf(%rip), %xmm14

.Lloop:
    chk     0(%r10)
    chk     32(%r10)
    chk     0(%r11)
    chk     32(%r11)

    side    %r10, -40, -80, %xmm10, %xmm11
    side    %r11, -120, -160, %xmm12, %xmm13
    movapd  %xmm10, %xmm8
    minsd   %xmm12, %xmm8
    movapd  %xmm11, %xmm9
    maxsd   %xmm13, %xmm9

    testq   %r8, %r8
    jz      .Lhllc
    cmpq    $0, (%rcx)
    jne     .Lhlle
    cmpq    $0, 8(%rcx)
    jne     .Lhlle
    jmp     .Lhllc

.Lhlle:
    ucomisd %xmm15, %xmm8
    ja      .Lcopyl
    ucomisd %xmm15, %xmm9
    jb      .Lcopyr
    movapd  %xmm9, %xmm10
    mulsd   %xmm8, %xmm10
    movapd  %xmm9, %xmm11
    subsd   %xmm8, %xmm11
    hlle 0
    hlle 1
    hlle 2
    hlle 3
    hlle 4
    jmp     .Lnext

.Lhllc:
    ucomisd %xmm15, %xmm8
    jae     .Lcopyl
    movsd   (%r11), %xmm3
    movsd   8(%r11), %xmm1
    movsd   (%r10), %xmm4
    movsd   8(%r10), %xmm2
    movapd  %xmm9, %xmm5
    subsd   %xmm1, %xmm5
    mulsd   %xmm5, %xmm3
    movapd  %xmm8, %xmm6
    subsd   %xmm2, %xmm6
    mulsd   %xmm6, %xmm4
    movapd  %xmm3, %xmm5
    mulsd   %xmm1, %xmm5
    movapd  %xmm4, %xmm6
    mulsd   %xmm2, %xmm6
    subsd   %xmm6, %xmm5
    addsd   32(%r10), %xmm5
    subsd   32(%r11), %xmm5
    subsd   %xmm4, %xmm3
    divsd   %xmm3, %xmm5
    movapd  %xmm5, %xmm6
    subsd   %xmm2, %xmm6
    mulsd   %xmm4, %xmm6
    addsd   32(%r10), %xmm6
    ucomisd %xmm15, %xmm5
    jae     .Lleft
    ucomisd %xmm15, %xmm9
    jb      .Lcopyr
    leaq    -120(%rsp), %rsi
    leaq    -160(%rsp), %rdx
    movq    %r11, %rax
    movapd  %xmm9, %xmm4
    jmp     .Lstar
.Lleft:
    leaq    -40(%rsp), %rsi
    leaq    -80(%rsp), %rdx
    movq    %r10, %rax
    movapd  %xmm8, %xmm4
.Lstar:
    movapd  %xmm4, %xmm1
    subsd   8(%rax), %xmm1
    movapd  %xmm4, %xmm2
    subsd   %xmm5, %xmm2
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3
    movsd   (%rsi), %xmm7
    mulsd   %xmm3, %xmm7
    fin 0
    movsd   (%rsi), %xmm7
    mulsd   %xmm3, %xmm7
    mulsd   %xmm5, %xmm7
    fin 1
    movsd   16(%rsi), %xmm7
    mulsd   %xmm3, %xmm7
    fin 2
    movsd   24(%rsi), %xmm7
    mulsd   %xmm3, %xmm7
    fin 3
    movsd   32(%rsi), %xmm7
    mulsd   %xmm3, %xmm7
    movapd  %xmm6, %xmm1
    mulsd   %xmm5, %xmm1
    movsd   32(%rax), %xmm10
    mulsd   8(%rax), %xmm10
    subsd   %xmm10, %xmm1
    divsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm7
    fin 4
    jmp     .Lnext

.Lcopyl:
    cpall -80
    jmp     .Lnext
.Lcopyr:
    cpall -160
    jmp     .Lnext
.Lzero:
    xorpd   %xmm1, %xmm1
    movsd   %xmm1, 0(%r9)
    movsd   %xmm1, 8(%r9)
    movsd   %xmm1, 16(%r9)
    movsd   %xmm1, 24(%r9)
    movsd   %xmm1, 32(%r9)

.Lnext:
    addq    $40, %r9
    addq    $56, %r10
    addq    $56, %r11
    addq    $8, %rcx
    decq    %rdi
    jnz     .Lloop
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
