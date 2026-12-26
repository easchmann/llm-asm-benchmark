    .text
    .globl spark_flattening
    .type spark_flattening, @function

.macro CELL o
    movsd   \o+88(%rax), %xmm0
    subsd   \o-24(%rax), %xmm0
    andpd   %xmm8, %xmm0
    movsd   \o+144(%rax), %xmm1
    subsd   \o-80(%rax), %xmm1
    andpd   %xmm8, %xmm1
    maxsd   %xmm13, %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   \o+40(%rax), %xmm3
    mulsd   \o+32(%rax), %xmm3
    divsd   %xmm3, %xmm0
    movapd  %xmm9, %xmm4
    subsd   %xmm2, %xmm4
    divsd   %xmm11, %xmm4
    minsd   %xmm12, %xmm4
    maxsd   %xmm14, %xmm4
    movapd  %xmm10, %xmm5
    subsd   %xmm0, %xmm5
    divsd   %xmm15, %xmm5
    minsd   %xmm12, %xmm5
    maxsd   %xmm5, %xmm4
    movsd   \o+64(%rax), %xmm6
    ucomisd \o-48(%rax), %xmm6
    jb      1f
    movapd  %xmm12, %xmm4
1:
    minsd   %xmm4, %xmm7
.endm

spark_flattening:
    movsd   c_abs(%rip), %xmm8
    movsd   c_085(%rip), %xmm9
    movsd   c_075(%rip), %xmm10
    movapd  %xmm9, %xmm11
    subsd   %xmm10, %xmm11
    movsd   c_1(%rip), %xmm12
    movsd   c_tiny(%rip), %xmm13
    xorpd   %xmm14, %xmm14
    movsd   c_025(%rip), %xmm15
    movapd  %xmm10, %xmm0
    subsd   %xmm15, %xmm0
    movapd  %xmm0, %xmm15
    leaq    168(%rsi), %rax
    xorq    %rcx, %rcx
.Lloop:
    movapd  %xmm12, %xmm7
    CELL    -56
    CELL    0
    CELL    56
    movsd   %xmm7, (%rdx,%rcx,8)
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
c_abs:  .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
c_085:  .double 0.85
c_075:  .double 0.75
c_1:    .double 1.0
c_tiny: .double 1e-99
c_025:  .double 0.25
    .section .note.GNU-stack,"",@progbits
