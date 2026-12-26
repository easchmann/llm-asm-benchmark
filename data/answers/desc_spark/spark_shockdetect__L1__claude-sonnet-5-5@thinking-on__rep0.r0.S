    .text
    .globl spark_shockdetect
    .type spark_shockdetect,@function

.macro CALC off, dst
    movsd   \off(%r8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   32+\off(%r8), \dst
    mulsd   40+\off(%r8), \dst
    divsd   %xmm1, \dst
    sqrtsd  \dst, \dst
.endm

spark_shockdetect:
    movq    %rsi, %r8
    xorq    %rcx, %rcx
.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone
    CALC    0, %xmm3
    CALC    56, %xmm4
    minsd   %xmm4, %xmm3
    CALC    112, %xmm5
    minsd   %xmm5, %xmm3
    movsd   32(%r8), %xmm6
    movsd   88(%r8), %xmm7
    movsd   144(%r8), %xmm8
    movapd  %xmm8, %xmm9
    subsd   %xmm6, %xmm9
    mulsd   .Lhalf(%rip), %xmm9
    andpd   .Labs(%rip), %xmm9
    minsd   %xmm7, %xmm6
    minsd   %xmm8, %xmm6
    mulsd   .Lhalf(%rip), %xmm6
    comisd  %xmm6, %xmm9
    setae   %al
    movsd   120(%r8), %xmm10
    subsd   8(%r8), %xmm10
    mulsd   .Lhalf(%rip), %xmm10
    mulsd   .Ltenth(%rip), %xmm3
    xorpd   .Lsign(%rip), %xmm3
    comisd  %xmm10, %xmm3
    setae   %r9b
    andb    %r9b, %al
    movzbl  %al, %eax
    movq    %rax, (%rdx,%rcx,8)
    addq    $56, %r8
    incq    %rcx
    jmp     .Lloop
.Ldone:
    ret

    .section .rodata
    .balign 16
.Labs:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lsign:
    .quad 0x8000000000000000, 0x8000000000000000
.Lhalf:
    .double 0.5
    .double 0.5
.Ltenth:
    .double 0.1
    .double 0.1
    .section .note.GNU-stack,"",@progbits
