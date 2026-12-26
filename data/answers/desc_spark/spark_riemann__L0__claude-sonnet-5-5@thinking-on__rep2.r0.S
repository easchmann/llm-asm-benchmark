    .text
    .globl spark_riemann
    .type spark_riemann, @function

.macro TINYCHK off, p
    movsd   \off(\p), %xmm1
    movapd  %xmm1, %xmm2
    cmpltsd %xmm0, %xmm1
    xorpd   %xmm3, %xmm3
    cmpltsd %xmm2, %xmm3
    andpd   %xmm3, %xmm1
    orpd    %xmm1, %xmm7
.endm

.macro STATE p, ub, fb
    movsd   0(\p), %xmm1
    movsd   8(\p), %xmm2
    movsd   16(\p), %xmm3
    movsd   24(\p), %xmm4
    movsd   32(\p), %xmm5
    movapd  %xmm2, %xmm6
    mulsd   %xmm2, %xmm6
    movapd  %xmm3, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm4, %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm1, \ub(%rsp)
    movapd  %xmm1, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, \ub+8(%rsp)
    movsd   %xmm7, \fb(%rsp)
    movapd  %xmm1, %xmm8
    mulsd   %xmm3, %xmm8
    movsd   %xmm8, \ub+16(%rsp)
    movapd  %xmm1, %xmm9
    mulsd   %xmm4, %xmm9
    movsd   %xmm9, \ub+24(%rsp)
    movapd  %xmm12, %xmm13
    mulsd   %xmm1, %xmm13
    mulsd   %xmm6, %xmm13
    addsd   48(\p), %xmm13
    movsd   %xmm13, \ub+32(%rsp)
    movapd  %xmm7, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, \fb+8(%rsp)
    movapd  %xmm7, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, \fb+16(%rsp)
    movapd  %xmm7, %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm6, \fb+24(%rsp)
    addsd   %xmm5, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   %xmm13, \fb+32(%rsp)
.endm

.macro STAR ub, fb, p, nreg, Sreg
    movapd  \Sreg, %xmm2
    subsd   %xmm1, %xmm2
    movsd   \ub(%rsp), %xmm3
    mulsd   \nreg, %xmm3
    divsd   %xmm2, %xmm3
    movsd   %xmm3, 160(%rsp)
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 168(%rsp)
    movsd   \ub+16(%rsp), %xmm3
    mulsd   \nreg, %xmm3
    divsd   %xmm2, %xmm3
    movsd   %xmm3, 176(%rsp)
    movsd   \ub+24(%rsp), %xmm3
    mulsd   \nreg, %xmm3
    divsd   %xmm2, %xmm3
    movsd   %xmm3, 184(%rsp)
    movsd   \ub+32(%rsp), %xmm3
    mulsd   \nreg, %xmm3
    divsd   %xmm2, %xmm3
    movapd  %xmm6, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   32(\p), %xmm8
    mulsd   8(\p), %xmm8
    subsd   %xmm8, %xmm7
    divsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm3
    movsd   %xmm3, 192(%rsp)
    .irp k,0,8,16,24,32
    movsd   160+\k(%rsp), %xmm3
    subsd   \ub+\k(%rsp), %xmm3
    mulsd   \Sreg, %xmm3
    addsd   \fb+\k(%rsp), %xmm3
    movsd   %xmm3, \k(%r9)
    .endr
.endm

spark_riemann:
    subq    $208, %rsp
    movsd   half(%rip), %xmm12
    addq    $56, %rsi
    leaq    1(%rdi), %r10
.Lloop:
    xorpd   %xmm7, %xmm7
    TINYCHK 0, %rdx
    TINYCHK 0, %rsi
    TINYCHK 32, %rdx
    TINYCHK 32, %rsi
    movmskpd %xmm7, %eax
    testl   $1, %eax
    jz      .Lnotiny
    xorpd   %xmm1, %xmm1
    .irp k,0,8,16,24,32
    movsd   %xmm1, \k(%r9)
    .endr
    jmp     .Lnext
.Lnotiny:
    movsd   40(%rdx), %xmm1
    mulsd   32(%rdx), %xmm1
    divsd   0(%rdx), %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   40(%rsi), %xmm2
    mulsd   32(%rsi), %xmm2
    divsd   0(%rsi), %xmm2
    sqrtsd  %xmm2, %xmm2
    movsd   8(%rdx), %xmm3
    movsd   8(%rsi), %xmm4
    movapd  %xmm3, %xmm10
    subsd   %xmm1, %xmm10
    movapd  %xmm4, %xmm8
    subsd   %xmm2, %xmm8
    minsd   %xmm8, %xmm10
    movapd  %xmm3, %xmm11
    addsd   %xmm1, %xmm11
    movapd  %xmm4, %xmm8
    addsd   %xmm2, %xmm8
    maxsd   %xmm8, %xmm11

    STATE   %rdx, 0, 80
    STATE   %rsi, 40, 120

    testq   %r8, %r8
    jz      .Lnonhyb
    cmpq    $0, (%rcx)
    jne     .Lhyb
    cmpq    $0, 8(%rcx)
    jne     .Lhyb
    jmp     .Lnonhyb
.Lhyb:
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm10
    ja      .LcopyFL
    comisd  %xmm1, %xmm11
    jb      .LcopyFR
    movapd  %xmm11, %xmm4
    subsd   %xmm10, %xmm4
    .irp k,0,8,16,24,32
    movapd  %xmm11, %xmm1
    mulsd   80+\k(%rsp), %xmm1
    movapd  %xmm10, %xmm2
    mulsd   120+\k(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movapd  %xmm11, %xmm2
    mulsd   %xmm10, %xmm2
    movsd   40+\k(%rsp), %xmm3
    subsd   \k(%rsp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm4, %xmm1
    movsd   %xmm1, \k(%r9)
    .endr
    jmp     .Lnext

.Lnonhyb:
    xorpd   %xmm8, %xmm8
    comisd  %xmm8, %xmm10
    jae     .LcopyFL
    movapd  %xmm11, %xmm5
    subsd   8(%rsi), %xmm5
    movapd  %xmm10, %xmm4
    subsd   8(%rdx), %xmm4
    movsd   120(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    movsd   80(%rsp), %xmm2
    mulsd   %xmm4, %xmm2
    subsd   %xmm2, %xmm1
    addsd   32(%rdx), %xmm1
    subsd   32(%rsi), %xmm1
    movsd   (%rsi), %xmm2
    mulsd   %xmm5, %xmm2
    movsd   (%rdx), %xmm3
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    divsd   %xmm2, %xmm1
    movsd   (%rdx), %xmm6
    mulsd   %xmm4, %xmm6
    movapd  %xmm1, %xmm7
    subsd   8(%rdx), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   32(%rdx), %xmm6
    xorpd   %xmm8, %xmm8
    comisd  %xmm8, %xmm1
    jae     .Lleft
    comisd  %xmm8, %xmm11
    jae     .Lright
    jmp     .LcopyFR
.Lleft:
    STAR    0, 80, %rdx, %xmm4, %xmm10
    jmp     .Lnext
.Lright:
    STAR    40, 120, %rsi, %xmm5, %xmm11
    jmp     .Lnext

.LcopyFL:
    .irp k,0,8,16,24,32
    movsd   80+\k(%rsp), %xmm1
    movsd   %xmm1, \k(%r9)
    .endr
    jmp     .Lnext
.LcopyFR:
    .irp k,0,8,16,24,32
    movsd   120+\k(%rsp), %xmm1
    movsd   %xmm1, \k(%r9)
    .endr
.Lnext:
    addq    $56, %rdx
    addq    $56, %rsi
    addq    $40, %r9
    addq    $8, %rcx
    decq    %r10
    jnz     .Lloop
    addq    $208, %rsp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
half:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
