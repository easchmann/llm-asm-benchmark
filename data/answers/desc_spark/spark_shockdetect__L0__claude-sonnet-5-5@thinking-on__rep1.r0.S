    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    56(%rsi), %r8
    xorl    %ecx, %ecx
    movsd   .Lhalf(%rip), %xmm8
    movsd   .Ltenth(%rip), %xmm9
    movapd  .Labsmask(%rip), %xmm10
    movapd  .Lsignmask(%rip), %xmm11

.Lloop:
    # cell i-1
    movsd   -24(%r8), %xmm4
    movsd   -56(%r8), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   -16(%r8), %xmm3
    mulsd   -24(%r8), %xmm3
    divsd   %xmm2, %xmm3
    sqrtsd  %xmm3, %xmm5

    # cell i
    movsd   32(%r8), %xmm1
    minsd   %xmm1, %xmm4
    movsd   (%r8), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   40(%r8), %xmm3
    mulsd   32(%r8), %xmm3
    divsd   %xmm2, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm3, %xmm5

    # cell i+1
    movsd   88(%r8), %xmm1
    minsd   %xmm1, %xmm4
    movsd   56(%r8), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   96(%r8), %xmm3
    mulsd   88(%r8), %xmm3
    divsd   %xmm2, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm3, %xmm5

    movsd   64(%r8), %xmm6
    subsd   -48(%r8), %xmm6
    mulsd   %xmm8, %xmm6
    movsd   88(%r8), %xmm7
    subsd   -24(%r8), %xmm7
    mulsd   %xmm8, %xmm7
    andpd   %xmm10, %xmm7
    mulsd   %xmm8, %xmm4
    mulsd   %xmm9, %xmm5
    xorpd   %xmm11, %xmm5

    xorl    %eax, %eax
    xorl    %r9d, %r9d
    ucomisd %xmm4, %xmm7
    setae   %al
    ucomisd %xmm6, %xmm5
    setae   %r9b
    andl    %r9d, %eax
    movq    %rax, (%rdx,%rcx,8)

    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lsignmask:
    .quad 0x8000000000000000, 0x8000000000000000
.Lhalf:
    .double 0.5
.Ltenth:
    .double 0.1
    .section .note.GNU-stack,"",@progbits
