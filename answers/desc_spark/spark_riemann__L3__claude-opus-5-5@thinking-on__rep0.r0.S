    .text
    .globl spark_riemann
    .type spark_riemann, @function

# Per-side block layout (offset from block base):
#  0..32 : conserved U[0..4]
# 40..72 : physical flux F[0..4]
# 80     : u
# 88     : p
# 96     : sound speed c
# Left block at 0(%rsp), right block at 128(%rsp), tiny at 256(%rsp)

.macro TINYCHK addr
    movsd   \addr, %xmm1
    ucomisd %xmm15, %xmm1
    jbe     1f
    ucomisd %xmm1, %xmm14
    ja      .Lzero
1:
.endm

.macro SIDE ptr, b
    movsd   0(\ptr), %xmm1          # rho
    movsd   8(\ptr), %xmm2          # u
    movsd   16(\ptr), %xmm3         # v
    movsd   24(\ptr), %xmm4         # w
    movsd   32(\ptr), %xmm5         # p
    movsd   40(\ptr), %xmm6         # gamma
    movsd   48(\ptr), %xmm7         # eint
    movapd  %xmm6, %xmm8
    mulsd   %xmm5, %xmm8
    divsd   %xmm1, %xmm8
    sqrtsd  %xmm8, %xmm8            # c
    movsd   %xmm2, \b+80(%rsp)
    movsd   %xmm5, \b+88(%rsp)
    movsd   %xmm8, \b+96(%rsp)
    movapd  %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm4, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm9           # u2+v2+w2
    movsd   .Lhalf(%rip), %xmm10
    mulsd   %xmm1, %xmm10           # 0.5*rho
    mulsd   %xmm10, %xmm9
    addsd   %xmm7, %xmm9            # E
    movsd   %xmm1, \b+0(%rsp)
    movapd  %xmm1, %xmm10
    mulsd   %xmm2, %xmm10           # rho*u
    movsd   %xmm10, \b+8(%rsp)
    movsd   %xmm10, \b+40(%rsp)
    movapd  %xmm1, %xmm11
    mulsd   %xmm3, %xmm11
    movsd   %xmm11, \b+16(%rsp)
    movapd  %xmm1, %xmm11
    mulsd   %xmm4, %xmm11
    movsd   %xmm11, \b+24(%rsp)
    movsd   %xmm9, \b+32(%rsp)
    movapd  %xmm10, %xmm11
    mulsd   %xmm2, %xmm11
    addsd   %xmm5, %xmm11
    movsd   %xmm11, \b+48(%rsp)
    movapd  %xmm10, %xmm11
    mulsd   %xmm3, %xmm11
    movsd   %xmm11, \b+56(%rsp)
    movapd  %xmm10, %xmm11
    mulsd   %xmm4, %xmm11
    movsd   %xmm11, \b+64(%rsp)
    movapd  %xmm9, %xmm11
    addsd   %xmm5, %xmm11
    mulsd   %xmm2, %xmm11
    movsd   %xmm11, \b+72(%rsp)
.endm

.macro COPY5 off
    movsd   \off+0(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   \off+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   \off+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   \off+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   \off+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
.endm

.macro HLLE1 k
    movsd   40+\k(%rsp), %xmm0
    mulsd   %xmm13, %xmm0
    movsd   168+\k(%rsp), %xmm1
    mulsd   %xmm12, %xmm1
    subsd   %xmm1, %xmm0
    movsd   128+\k(%rsp), %xmm1
    subsd   \k(%rsp), %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm10, %xmm0
    movsd   %xmm0, \k(%r9)
.endm

spark_riemann:
    pushq   %rbx
    subq    $272, %rsp
    movsd   %xmm0, 256(%rsp)
    xorl    %eax, %eax
    movq    %rdx, %r10
    leaq    56(%rsi), %r11

.Lloop:
    xorpd   %xmm15, %xmm15
    movsd   256(%rsp), %xmm14
    TINYCHK 0(%r10)
    TINYCHK 32(%r10)
    TINYCHK 0(%r11)
    TINYCHK 32(%r11)

    SIDE %r10, 0
    SIDE %r11, 128

    movsd   80(%rsp), %xmm12
    subsd   96(%rsp), %xmm12
    movsd   208(%rsp), %xmm0
    subsd   224(%rsp), %xmm0
    minsd   %xmm0, %xmm12           # SL
    movsd   80(%rsp), %xmm13
    addsd   96(%rsp), %xmm13
    movsd   208(%rsp), %xmm0
    addsd   224(%rsp), %xmm0
    maxsd   %xmm0, %xmm13           # SR

    testq   %r8, %r8
    jz      .Lhllc
    movq    (%rcx), %rbx
    orq     8(%rcx), %rbx
    jz      .Lhllc

    # HLLE
    ucomisd %xmm15, %xmm12
    ja      .LcopyL
    ucomisd %xmm13, %xmm15
    ja      .LcopyR
    movapd  %xmm13, %xmm11
    mulsd   %xmm12, %xmm11          # SR*SL
    movapd  %xmm13, %xmm10
    subsd   %xmm12, %xmm10          # SR-SL
    HLLE1 0
    HLLE1 8
    HLLE1 16
    HLLE1 24
    HLLE1 32
    jmp     .Lnext

.Lhllc:
    ucomisd %xmm15, %xmm12
    jae     .LcopyL
    movapd  %xmm13, %xmm0
    subsd   208(%rsp), %xmm0        # SR-uR
    movsd   136(%rsp), %xmm2
    mulsd   %xmm0, %xmm2            # rhoR uR (SR-uR)
    movsd   128(%rsp), %xmm3
    mulsd   %xmm0, %xmm3            # rhoR (SR-uR)
    movapd  %xmm12, %xmm1
    subsd   80(%rsp), %xmm1         # SL-uL
    movsd   8(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    subsd   %xmm4, %xmm2
    movsd   0(%rsp), %xmm5
    mulsd   %xmm1, %xmm5            # rhoL (SL-uL)
    subsd   %xmm5, %xmm3
    addsd   88(%rsp), %xmm2
    subsd   216(%rsp), %xmm2
    divsd   %xmm3, %xmm2            # qs
    movapd  %xmm2, %xmm3
    subsd   80(%rsp), %xmm3
    mulsd   %xmm5, %xmm3
    addsd   88(%rsp), %xmm3         # ps

    ucomisd %xmm15, %xmm2
    jb      1f
    leaq    0(%rsp), %rbx
    movapd  %xmm12, %xmm1
    jmp     .Lstar
1:
    ucomisd %xmm15, %xmm13
    jb      .LcopyR
    leaq    128(%rsp), %rbx
    movapd  %xmm13, %xmm1

.Lstar:
    movapd  %xmm1, %xmm4
    subsd   %xmm2, %xmm4            # S-qs
    movapd  %xmm1, %xmm5
    subsd   80(%rbx), %xmm5
    divsd   %xmm4, %xmm5            # r

    movsd   0(%rbx), %xmm6
    mulsd   %xmm5, %xmm6
    movapd  %xmm6, %xmm7            # rho*r
    subsd   0(%rbx), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   40(%rbx), %xmm6
    movsd   %xmm6, 0(%r9)

    movapd  %xmm7, %xmm6
    mulsd   %xmm2, %xmm6
    subsd   8(%rbx), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   48(%rbx), %xmm6
    movsd   %xmm6, 8(%r9)

    movsd   16(%rbx), %xmm6
    mulsd   %xmm5, %xmm6
    subsd   16(%rbx), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   56(%rbx), %xmm6
    movsd   %xmm6, 16(%r9)

    movsd   24(%rbx), %xmm6
    mulsd   %xmm5, %xmm6
    subsd   24(%rbx), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   64(%rbx), %xmm6
    movsd   %xmm6, 24(%r9)

    movapd  %xmm3, %xmm6
    mulsd   %xmm2, %xmm6            # ps*qs
    movsd   88(%rbx), %xmm7
    mulsd   80(%rbx), %xmm7         # p*u
    subsd   %xmm7, %xmm6
    divsd   %xmm4, %xmm6
    movsd   32(%rbx), %xmm7
    mulsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7            # E*
    subsd   32(%rbx), %xmm7
    mulsd   %xmm1, %xmm7
    addsd   72(%rbx), %xmm7
    movsd   %xmm7, 32(%r9)
    jmp     .Lnext

.Lzero:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   %xmm0, 8(%r9)
    movsd   %xmm0, 16(%r9)
    movsd   %xmm0, 24(%r9)
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

.LcopyL:
    COPY5 40
    jmp     .Lnext

.LcopyR:
    COPY5 168

.Lnext:
    addq    $56, %r10
    addq    $56, %r11
    addq    $40, %r9
    addq    $8, %rcx
    incq    %rax
    cmpq    %rdi, %rax
    jle     .Lloop

    addq    $272, %rsp
    popq    %rbx
    ret
    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
