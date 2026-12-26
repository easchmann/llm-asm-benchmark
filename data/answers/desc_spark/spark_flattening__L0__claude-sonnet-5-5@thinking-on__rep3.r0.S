    .text
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    pcmpeqd %xmm15, %xmm15
    psrlq   $1, %xmm15
    movsd   .Lc1(%rip), %xmm8
    xorpd   %xmm9, %xmm9
    movsd   .Lc085(%rip), %xmm10
    movapd  %xmm10, %xmm11
    movsd   .Lc075(%rip), %xmm12
    subsd   %xmm12, %xmm11
    movsd   .Lc05(%rip), %xmm13
    movsd   .Lc1e99(%rip), %xmm14
    leaq    168(%rsi), %rax
.Louter:
    movapd  %xmm8, %xmm7
    leaq    -56(%rax), %r8
    movl    $3, %ecx
.Linner:
    movsd   88(%r8), %xmm0
    subsd   -24(%r8), %xmm0
    andpd   %xmm15, %xmm0
    movsd   144(%r8), %xmm1
    subsd   -80(%r8), %xmm1
    andpd   %xmm15, %xmm1
    maxsd   %xmm14, %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movapd  %xmm10, %xmm3
    subsd   %xmm2, %xmm3
    divsd   %xmm11, %xmm3
    minsd   %xmm8, %xmm3
    maxsd   %xmm9, %xmm3
    movsd   40(%r8), %xmm4
    mulsd   32(%r8), %xmm4
    divsd   %xmm4, %xmm0
    movapd  %xmm12, %xmm5
    subsd   %xmm0, %xmm5
    divsd   %xmm13, %xmm5
    minsd   %xmm8, %xmm5
    maxsd   %xmm5, %xmm3
    movsd   64(%r8), %xmm6
    comisd  -48(%r8), %xmm6
    jb      1f
    movapd  %xmm8, %xmm3
1:
    minsd   %xmm3, %xmm7
    addq    $56, %r8
    decl    %ecx
    jnz     .Linner
    movsd   %xmm7, (%rdx)
    addq    $8, %rdx
    addq    $56, %rax
    decq    %rdi
    jnz     .Louter
.Ldone:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 8
.Lc1:    .double 1.0
.Lc085:  .double 0.85
.Lc075:  .double 0.75
.Lc05:   .double 0.5
.Lc1e99: .double 1e-99
    .section .note.GNU-stack,"",@progbits
