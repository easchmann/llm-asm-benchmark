        .text
        .globl spark_flattening
        .type spark_flattening, @function

        .macro VAL ptr
        movsd   8+56(\ptr), %xmm1
        movsd   8-56(\ptr), %xmm2
        movsd   one(%rip), %xmm0
        ucomisd %xmm2, %xmm1
        jae     1f
        movsd   88(\ptr), %xmm1
        subsd   -24(\ptr), %xmm1
        andpd   absmask(%rip), %xmm1
        movsd   144(\ptr), %xmm2
        subsd   -80(\ptr), %xmm2
        andpd   absmask(%rip), %xmm2
        maxsd   tiny(%rip), %xmm2
        movapd  %xmm1, %xmm3
        divsd   %xmm2, %xmm3
        movsd   40(\ptr), %xmm4
        mulsd   32(\ptr), %xmm4
        divsd   %xmm4, %xmm1
        movsd   c085(%rip), %xmm5
        subsd   %xmm3, %xmm5
        divsd   %xmm8, %xmm5
        maxsd   zero(%rip), %xmm5
        minsd   one(%rip), %xmm5
        movsd   c075(%rip), %xmm6
        subsd   %xmm1, %xmm6
        divsd   c05(%rip), %xmm6
        minsd   one(%rip), %xmm6
        maxsd   %xmm6, %xmm5
        movapd  %xmm5, %xmm0
1:
        .endm

spark_flattening:
        movsd   c085(%rip), %xmm8
        subsd   c075(%rip), %xmm8
        leaq    168(%rsi), %rax
        xorl    %ecx, %ecx
.Lloop:
        cmpq    %rdi, %rcx
        jge     .Ldone
        leaq    -56(%rax), %r8
        VAL     %r8
        movapd  %xmm0, %xmm7
        VAL     %rax
        minsd   %xmm0, %xmm7
        leaq    56(%rax), %r8
        VAL     %r8
        minsd   %xmm0, %xmm7
        movsd   %xmm7, (%rdx,%rcx,8)
        addq    $56, %rax
        incq    %rcx
        jmp     .Lloop
.Ldone:
        ret

        .section .rodata
        .balign 16
absmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
one:    .double 1.0
zero:   .double 0.0
tiny:   .double 1e-99
c085:   .double 0.85
c075:   .double 0.75
c05:    .double 0.5
        .section .note.GNU-stack,"",@progbits
