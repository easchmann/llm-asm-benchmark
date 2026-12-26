    .text
    .globl spark_riemann
    .type spark_riemann, @function

# Check for 0 < x < tiny at \off(\reg); jump to .Lzero if so
.macro TCHK off, reg
    movsd   \off(\reg), %xmm1
    ucomisd %xmm15, %xmm1
    jbe     1f
    ucomisd %xmm14, %xmm1
    jb      .Lzero
1:
.endm

# Compute U_K (at base) and F_K (at base+40) for state pointed by st
.macro UF st, base
    movsd   0(\st), %xmm0          # rho
    movsd   8(\st), %xmm1          # u
    movsd   16(\st), %xmm2         # v
    movsd   24(\st), %xmm3         # w
    movapd  %xmm1, %xmm4
    mulsd   %xmm1, %xmm4           # u*u
    movapd  %xmm2, %xmm5
    mulsd   %xmm2, %xmm5           # v*v
    addsd   %xmm5, %xmm4
    movapd  %xmm3, %xmm5
    mulsd   %xmm3, %xmm5           # w*w
    addsd   %xmm5, %xmm4           # sum
    movapd  %xmm13, %xmm5
    mulsd   %xmm0, %xmm5           # 0.5*rho
    mulsd   %xmm5, %xmm4
    addsd   48(\st), %xmm4         # E
    movsd   %xmm0, \base(%rsp)     # U0 = rho
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5           # rho*u
    movsd   %xmm5, \base+8(%rsp)   # U1
    movsd   %xmm5, \base+40(%rsp)  # F0
    movapd  %xmm0, %xmm6
    mulsd   %xmm2, %xmm6           # rho*v
    movsd   %xmm6, \base+16(%rsp)  # U2
    movapd  %xmm0, %xmm7
    mulsd   %xmm3, %xmm7           # rho*w
    movsd   %xmm7, \base+24(%rsp)  # U3
    movsd   %xmm4, \base+32(%rsp)  # U4 = E
    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   32(\st), %xmm6         # rho*u*u + p
    movsd   %xmm6, \base+48(%rsp)  # F1
    movapd  %xmm5, %xmm6
    mulsd   %xmm2, %xmm6           # rho*u*v
    movsd   %xmm6, \base+56(%rsp)  # F2
    movapd  %xmm5, %xmm6
    mulsd   %xmm3, %xmm6           # rho*u*w
    movsd   %xmm6, \base+64(%rsp)  # F3
    movapd  %xmm4, %xmm6
    addsd   32(\st), %xmm6
    mulsd   %xmm1, %xmm6           # (E+p)*u
    movsd   %xmm6, \base+72(%rsp)  # F4
.endm

spark_riemann:
    subq    $168, %rsp
    leaq    1(%rdi), %rdi          # number of faces
    movq    %rdx, %r10             # L ptr: qp cell -1
    leaq    56(%rsi), %r11         # R ptr: qm cell 0
    movapd  %xmm0, %xmm14          # tiny
    xorpd   %xmm15, %xmm15         # 0
    movsd   .Lhalf(%rip), %xmm13   # 0.5

.Lloop:
    TCHK    0, %r10
    TCHK    0, %r11
    TCHK    32, %r10
    TCHK    32, %r11

    # wave speeds
    movsd   0(%r10), %xmm0
    movsd   8(%r10), %xmm1
    movsd   32(%r10), %xmm2
    movsd   40(%r10), %xmm3
    mulsd   %xmm2, %xmm3
    divsd   %xmm0, %xmm3
    sqrtsd  %xmm3, %xmm3           # cL
    movapd  %xmm1, %xmm4
    subsd   %xmm3, %xmm4           # uL-cL
    addsd   %xmm1, %xmm3           # uL+cL

    movsd   0(%r11), %xmm5
    movsd   8(%r11), %xmm6
    movsd   32(%r11), %xmm7
    movsd   40(%r11), %xmm8
    mulsd   %xmm7, %xmm8
    divsd   %xmm5, %xmm8
    sqrtsd  %xmm8, %xmm8           # cR
    movapd  %xmm6, %xmm9
    subsd   %xmm8, %xmm9           # uR-cR
    addsd   %xmm6, %xmm8           # uR+cR
    minsd   %xmm9, %xmm4           # SL
    maxsd   %xmm8, %xmm3           # SR
    movapd  %xmm4, %xmm8           # SL
    movapd  %xmm3, %xmm9           # SR

    UF      %r10, 0
    UF      %r11, 80

    testq   %r8, %r8
    jz      .Lhllc
    movq    (%rcx), %rax
    orq     8(%rcx), %rax
    jz      .Lhllc

    # HLLE
    ucomisd %xmm15, %xmm8
    ja      .LcopyFL
    ucomisd %xmm15, %xmm9
    jb      .LcopyFR
    movapd  %xmm9, %xmm10
    subsd   %xmm8, %xmm10          # SR-SL
    movapd  %xmm9, %xmm11
    mulsd   %xmm8, %xmm11          # SR*SL
    .irp v, 0, 1, 2, 3, 4
    movsd   40+8*\v(%rsp), %xmm0
    mulsd   %xmm9, %xmm0           # SR*FL
    movsd   120+8*\v(%rsp), %xmm1
    mulsd   %xmm8, %xmm1           # SL*FR
    subsd   %xmm1, %xmm0
    movsd   80+8*\v(%rsp), %xmm2
    subsd   8*\v(%rsp), %xmm2      # UR-UL
    mulsd   %xmm11, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm10, %xmm0
    movsd   %xmm0, 8*\v(%r9)
    .endr
    jmp     .Lnext

.Lhllc:
    ucomisd %xmm15, %xmm8
    jae     .LcopyFL
    movsd   8(%r10), %xmm1         # uL
    movapd  %xmm8, %xmm2
    subsd   %xmm1, %xmm2           # SL-uL
    movsd   0(%r10), %xmm3
    mulsd   %xmm2, %xmm3           # rhoL*(SL-uL)
    movsd   8(%r11), %xmm4         # uR
    movapd  %xmm9, %xmm5
    subsd   %xmm4, %xmm5           # SR-uR
    movsd   0(%r11), %xmm6
    mulsd   %xmm5, %xmm6           # rhoR*(SR-uR)
    movapd  %xmm6, %xmm7
    subsd   %xmm3, %xmm7           # denominator
    movsd   88(%rsp), %xmm10       # rhoR*uR
    mulsd   %xmm5, %xmm10
    movsd   8(%rsp), %xmm11        # rhoL*uL
    mulsd   %xmm2, %xmm11
    subsd   %xmm11, %xmm10
    addsd   32(%r10), %xmm10
    subsd   32(%r11), %xmm10
    divsd   %xmm7, %xmm10          # qs
    movapd  %xmm10, %xmm11
    subsd   %xmm1, %xmm11          # qs-uL
    mulsd   %xmm3, %xmm11
    addsd   32(%r10), %xmm11       # ps

    ucomisd %xmm15, %xmm10
    jb      1f
    movq    %r10, %rdx
    movq    %rsp, %rsi
    movapd  %xmm8, %xmm12
    jmp     .Lstar
1:
    ucomisd %xmm15, %xmm9
    jb      .LcopyFR
    movq    %r11, %rdx
    leaq    80(%rsp), %rsi
    movapd  %xmm9, %xmm12

.Lstar:
    movapd  %xmm12, %xmm0
    subsd   %xmm10, %xmm0          # d = S - qs
    movapd  %xmm12, %xmm1
    subsd   8(%rdx), %xmm1         # S - u
    movsd   0(%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2           # Us0
    movapd  %xmm2, %xmm3
    mulsd   %xmm10, %xmm3          # Us1
    movsd   16(%rsi), %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm0, %xmm4           # Us2
    movsd   24(%rsi), %xmm5
    mulsd   %xmm1, %xmm5
    divsd   %xmm0, %xmm5           # Us3
    movsd   32(%rsi), %xmm6
    mulsd   %xmm1, %xmm6
    divsd   %xmm0, %xmm6           # E*(S-u)/d
    movapd  %xmm11, %xmm7
    mulsd   %xmm10, %xmm7          # ps*qs
    movsd   32(%rdx), %xmm1
    mulsd   8(%rdx), %xmm1         # p*u
    subsd   %xmm1, %xmm7
    divsd   %xmm0, %xmm7
    addsd   %xmm7, %xmm6           # Us4

    subsd   0(%rsi), %xmm2
    mulsd   %xmm12, %xmm2
    addsd   40(%rsi), %xmm2
    movsd   %xmm2, 0(%r9)
    subsd   8(%rsi), %xmm3
    mulsd   %xmm12, %xmm3
    addsd   48(%rsi), %xmm3
    movsd   %xmm3, 8(%r9)
    subsd   16(%rsi), %xmm4
    mulsd   %xmm12, %xmm4
    addsd   56(%rsi), %xmm4
    movsd   %xmm4, 16(%r9)
    subsd   24(%rsi), %xmm5
    mulsd   %xmm12, %xmm5
    addsd   64(%rsi), %xmm5
    movsd   %xmm5, 24(%r9)
    subsd   32(%rsi), %xmm6
    mulsd   %xmm12, %xmm6
    addsd   72(%rsi), %xmm6
    movsd   %xmm6, 32(%r9)
    jmp     .Lnext

.LcopyFL:
    movups  40(%rsp), %xmm0
    movups  56(%rsp), %xmm1
    movsd   72(%rsp), %xmm2
    movups  %xmm0, 0(%r9)
    movups  %xmm1, 16(%r9)
    movsd   %xmm2, 32(%r9)
    jmp     .Lnext

.LcopyFR:
    movups  120(%rsp), %xmm0
    movups  136(%rsp), %xmm1
    movsd   152(%rsp), %xmm2
    movups  %xmm0, 0(%r9)
    movups  %xmm1, 16(%r9)
    movsd   %xmm2, 32(%r9)
    jmp     .Lnext

.Lzero:
    movups  %xmm15, 0(%r9)
    movups  %xmm15, 16(%r9)
    movsd   %xmm15, 32(%r9)

.Lnext:
    addq    $56, %r10
    addq    $56, %r11
    addq    $8, %rcx
    addq    $40, %r9
    decq    %rdi
    jnz     .Lloop

    addq    $168, %rsp
    ret
    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
