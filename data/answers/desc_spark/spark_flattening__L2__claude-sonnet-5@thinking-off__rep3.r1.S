.text
.globl spark_flattening
.type spark_flattening,@function

.macro COMPUTE_F dst, jreg
    movq    \jreg, %rax
    addq    $3, %rax
    imulq   $7, %rax, %rax
    leaq    (%rsi,%rax,8), %rcx

    movsd   32(%rcx), %xmm0

    movsd   56+32(%rcx), %xmm1
    movsd   -56+32(%rcx), %xmm2

    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3
    andpd   PD_ABS_MASK(%rip), %xmm3

    movsd   112+32(%rcx), %xmm4
    movsd   -112+32(%rcx), %xmm5

    movsd   %xmm4, %xmm6
    subsd   %xmm5, %xmm6
    andpd   PD_ABS_MASK(%rip), %xmm6

    movsd   ETA(%rip), %xmm7
    maxsd   %xmm7, %xmm6

    movsd   %xmm3, %xmm8
    divsd   %xmm6, %xmm8

    movsd   40(%rcx), %xmm9
    mulsd   %xmm0, %xmm9
    movsd   %xmm3, %xmm10
    divsd   %xmm9, %xmm10

    movsd   C085(%rip), %xmm11
    subsd   %xmm8, %xmm11
    mulsd   C_INV010(%rip), %xmm11
    xorpd   %xmm12, %xmm12
    maxsd   %xmm12, %xmm11
    movsd   C1(%rip), %xmm12
    minsd   %xmm12, %xmm11

    movsd   56+8(%rcx), %xmm13
    movsd   -56+8(%rcx), %xmm14

    comisd  %xmm14, %xmm13
    jb      1f
    movsd   C1(%rip), \dst
    jmp     2f
1:
    movsd   C075(%rip), %xmm15
    subsd   %xmm10, %xmm15
    mulsd   C_INV050(%rip), %xmm15
    xorpd   %xmm0, %xmm0
    maxsd   %xmm0, %xmm15
    movsd   C1(%rip), %xmm0
    minsd   %xmm0, %xmm15
    movsd   %xmm11, \dst
    maxsd   %xmm15, \dst
2:
.endm

.section .rodata
.align 16
PD_ABS_MASK:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.align 8
ETA:
    .double 1e-99
C085:
    .double 0.85
C075:
    .double 0.75
C1:
    .double 1.0
C_INV010:
    .double 10.0
C_INV050:
    .double 2.0

.text
spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r9, %r9

.Lloop:
    movq    %r9, %r10
    decq    %r10
    COMPUTE_F %xmm1, %r10

    movq    %r9, %r10
    COMPUTE_F %xmm2, %r10

    movq    %r9, %r10
    incq    %r10
    COMPUTE_F %xmm3, %r10

    minsd   %xmm2, %xmm1
    minsd   %xmm3, %xmm1

    movsd   %xmm1, (%rdx,%r9,8)

    incq    %r9
    cmpq    %rdi, %r9
    jl      .Lloop

.Ldone:
    ret

.size spark_flattening, .-spark_flattening
