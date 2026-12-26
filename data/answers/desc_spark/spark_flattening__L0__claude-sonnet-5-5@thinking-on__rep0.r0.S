    .text
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    movapd  absmask(%rip), %xmm8
    movsd   c_tiny(%rip), %xmm9
    movsd   c_085(%rip), %xmm10
    movsd   c_075(%rip), %xmm11
    movapd  %xmm10, %xmm12
    subsd   %xmm11, %xmm12          # 0.85 - 0.75
    movsd   c_one(%rip), %xmm13
    xorpd   %xmm14, %xmm14
    movapd  %xmm11, %xmm15
    subsd   c_025(%rip), %xmm15     # 0.75 - 0.25
    leaq    112(%rsi), %r8
1:
    movapd  %xmm13, %xmm7
    movq    %r8, %rax
    movl    $3, %ecx
2:
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   %xmm8, %xmm0
    andpd   %xmm8, %xmm1
    maxsd   %xmm9, %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # beta
    movsd   40(%rax), %xmm3
    mulsd   32(%rax), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4            # z
    movapd  %xmm10, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm12, %xmm5
    minsd   %xmm13, %xmm5
    maxsd   %xmm14, %xmm5
    movsd   64(%rax), %xmm6
    comisd  -48(%rax), %xmm6
    jae     3f
    movapd  %xmm11, %xmm3
    subsd   %xmm4, %xmm3
    divsd   %xmm15, %xmm3
    minsd   %xmm13, %xmm3
    maxsd   %xmm3, %xmm5
    jmp     4f
3:
    movapd  %xmm13, %xmm5
4:
    minsd   %xmm5, %xmm7
    addq    $56, %rax
    decl    %ecx
    jnz     2b
    movsd   %xmm7, (%rdx)
    addq    $8, %rdx
    addq    $56, %r8
    decq    %rdi
    jnz     1b
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
c_tiny: .double 1e-99
c_085:  .double 0.85
c_075:  .double 0.75
c_025:  .double 0.25
c_one:  .double 1.0
    .section .note.GNU-stack,"",@progbits
