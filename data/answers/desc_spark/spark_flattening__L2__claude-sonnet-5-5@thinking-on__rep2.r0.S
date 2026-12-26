    .text
    .globl spark_flattening
    .type spark_flattening, @function

.macro FCOMP r
    movsd   88(\r), %xmm1
    subsd   -24(\r), %xmm1
    andpd   %xmm14, %xmm1          # dp
    movsd   144(\r), %xmm2
    subsd   -80(\r), %xmm2
    andpd   %xmm14, %xmm2
    maxsd   %xmm13, %xmm2          # max(eta,|dp2|)
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3           # b
    movapd  %xmm8, %xmm0
    subsd   %xmm3, %xmm0
    divsd   %xmm10, %xmm0
    minsd   %xmm12, %xmm0
    maxsd   %xmm15, %xmm0          # a
    movsd   40(\r), %xmm4
    mulsd   32(\r), %xmm4          # gamma*p
    divsd   %xmm4, %xmm1           # Z
    movapd  %xmm9, %xmm3
    subsd   %xmm1, %xmm3
    divsd   %xmm11, %xmm3
    minsd   %xmm12, %xmm3
    maxsd   %xmm3, %xmm0           # f
    movsd   64(\r), %xmm5          # u_{j+1}
    cmpltsd 8-56(\r), %xmm5        # u_{j+1} < u_{j-1}
    andpd   %xmm5, %xmm0
    andnpd  %xmm12, %xmm5
    orpd    %xmm5, %xmm0
.endm

spark_flattening:
    movsd   .Lc085(%rip), %xmm8
    movsd   .Lc075(%rip), %xmm9
    movapd  %xmm8, %xmm10
    subsd   %xmm9, %xmm10          # 0.85-0.75
    movapd  %xmm9, %xmm11
    subsd   .Lc025(%rip), %xmm11   # 0.75-0.25
    movsd   .Lc1(%rip), %xmm12
    movsd   .Leta(%rip), %xmm13
    movsd   .Labs(%rip), %xmm14
    xorpd   %xmm15, %xmm15
    leaq    112(%rsi), %rax
    FCOMP   %rax
    movapd  %xmm0, %xmm6
    leaq    168(%rsi), %rax
    FCOMP   %rax
    movapd  %xmm0, %xmm7
    leaq    224(%rsi), %rax
1:
    FCOMP   %rax
    movapd  %xmm6, %xmm1
    minsd   %xmm7, %xmm1
    minsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)
    movapd  %xmm7, %xmm6
    movapd  %xmm0, %xmm7
    addq    $56, %rax
    addq    $8, %rdx
    decq    %rdi
    jnz     1b
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
    .balign 16
.Labs:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lc085: .double 0.85
.Lc075: .double 0.75
.Lc025: .double 0.25
.Lc1:   .double 1.0
.Leta:  .double 1e-99
    .section .note.GNU-stack,"",@progbits
