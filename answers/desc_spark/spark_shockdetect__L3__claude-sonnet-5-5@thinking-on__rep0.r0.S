.text
.globl spark_shockdetect
.type spark_shockdetect,@function
spark_shockdetect:
    test    %rdi, %rdi
    jle     .Ldone
    movq    %rdx, %r10
    lea     56(%rsi), %r8
    xorl    %ecx, %ecx
    movsd   .Lhalf(%rip), %xmm8
    movsd   .Lneg01(%rip), %xmm9
    movapd  .Labsmask(%rip), %xmm10
.Lloop:
    movsd   -16(%r8), %xmm1
    mulsd   -24(%r8), %xmm1
    movsd   -56(%r8), %xmm7
    maxsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   40(%r8), %xmm2
    mulsd   32(%r8), %xmm2
    movsd   (%r8), %xmm7
    maxsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm2
    sqrtsd  %xmm2, %xmm2
    movsd   96(%r8), %xmm3
    mulsd   88(%r8), %xmm3
    movsd   56(%r8), %xmm7
    maxsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm2, %xmm1
    minsd   %xmm3, %xmm1
    movsd   -24(%r8), %xmm4
    movsd   32(%r8), %xmm5
    movsd   88(%r8), %xmm6
    minsd   %xmm4, %xmm5
    minsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm6
    andpd   %xmm10, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm8, %xmm5
    ucomisd %xmm5, %xmm6
    setae   %al
    movsd   64(%r8), %xmm6
    subsd   -48(%r8), %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm9, %xmm1
    ucomisd %xmm6, %xmm1
    setae   %r9b
    andb    %r9b, %al
    movzbl  %al, %eax
    movq    %rax, (%r10,%rcx,8)
    incq    %rcx
    addq    $56, %r8
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret

.section .rodata
.p2align 4
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lhalf:
    .double 0.5
.Lneg01:
    .double -0.1
