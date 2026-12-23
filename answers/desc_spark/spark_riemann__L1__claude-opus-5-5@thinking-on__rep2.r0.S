    .section .rodata
    .align 8
.LChalf:
    .double 0.5

    .text
    .globl spark_riemann
    .type spark_riemann, @function

# Register use inside the face loop:
#   rax = left state  (qp of cell f-1 = qp + 56*f)
#   r11 = right state (qm of cell f   = qm + 56*(f+1))
#   r9  = flux of face f, r10 = f, rdi = n, rcx = shock, r8 = hybrid
#   xmm12 = SL, xmm13 = SR, xmm14 = 0.0, xmm15 = tiny
#   rdx = state K and rsi = U_K on the stack (HLLC only)
# Stack: U_L 0..39, F_L 40..79, U_R 80..119, F_R 120..159

# Jump to .Lzero if 0 < value < tiny
.macro TCHK off, base
    movsd   \off(\base), %xmm0
    ucomisd %xmm14, %xmm0
    jbe     1f
    ucomisd %xmm0, %xmm15
    ja      .Lzero
1:
.endm

# Fill U at \off(%rsp) and F at \off+40(%rsp) for the state at \base
.macro UF base, off
    movsd   0(\base), %xmm0
    movsd   8(\base), %xmm1
    movsd   16(\base), %xmm2
    movsd   24(\base), %xmm3
    movsd   %xmm0, \off(%rsp)
    movapd  %xmm0, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, \off+8(%rsp)
    movsd   %xmm4, \off+40(%rsp)
    movapd  %xmm0, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, \off+16(%rsp)
    movapd  %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, \off+24(%rsp)
    movapd  %xmm4, %xmm5
    mulsd   %xmm1, %xmm5
    addsd   32(\base), %xmm5
    movsd   %xmm5, \off+48(%rsp)
    movapd  %xmm4, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, \off+56(%rsp)
    movapd  %xmm4, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, \off+64(%rsp)
    movapd  %xmm1, %xmm5
    mulsd   %xmm1, %xmm5
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm5
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm5
    mulsd   .LChalf(%rip), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   48(\base), %xmm0
    movsd   %xmm0, \off+32(%rsp)
    addsd   32(\base), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, \off+72(%rsp)
.endm

# HLLE component v (xmm0 = SR-SL, xmm1 = SR*SL)
.macro HLLE1 v
    movsd   40+\v(%rsp), %xmm2
    mulsd   %xmm13, %xmm2
    movsd   120+\v(%rsp), %xmm3
    mulsd   %xmm12, %xmm3
    subsd   %xmm3, %xmm2
    movsd   80+\v(%rsp), %xmm3
    subsd   0+\v(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, \v(%r9)
.endm

# HLLC: F_v = F_K,v + S*(Us_v - U_K,v)
.macro HLLC1 reg, v
    subsd   \v(%rsi), \reg
    mulsd   %xmm9, \reg
    addsd   40+\v(%rsi), \reg
    movsd   \reg, \v(%r9)
.endm

spark_riemann:
    subq    $168, %rsp
    movapd  %xmm0, %xmm15
    xorpd   %xmm14, %xmm14
    xorq    %r10, %r10
    movq    %rdx, %rax
    leaq    56(%rsi), %r11

.Lloop:
    TCHK    0, %rax
    TCHK    0, %r11
    TCHK    32, %rax
    TCHK    32, %r11

    UF      %rax, 0
    UF      %r11, 80

    # sound speeds
    movsd   40(%rax), %xmm0
    mulsd   32(%rax), %xmm0
    divsd   0(%rax), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   40(%r11), %xmm1
    mulsd   32(%r11), %xmm1
    divsd   0(%r11), %xmm1
    sqrtsd  %xmm1, %xmm1

    # SL, SR
    movsd   8(%rax), %xmm12
    subsd   %xmm0, %xmm12
    movsd   8(%r11), %xmm2
    subsd   %xmm1, %xmm2
    minsd   %xmm2, %xmm12
    movsd   8(%rax), %xmm13
    addsd   %xmm0, %xmm13
    movsd   8(%r11), %xmm2
    addsd   %xmm1, %xmm2
    maxsd   %xmm2, %xmm13

    # choose solver
    testq   %r8, %r8
    jz      .Lhllc
    cmpq    $0, (%rcx,%r10,8)
    jne     .Lhlle
    cmpq    $0, 8(%rcx,%r10,8)
    je      .Lhllc

.Lhlle:
    ucomisd %xmm14, %xmm12
    ja      .LcopyFL
    ucomisd %xmm13, %xmm14
    ja      .LcopyFR
    movapd  %xmm13, %xmm0
    subsd   %xmm12, %xmm0
    movapd  %xmm13, %xmm1
    mulsd   %xmm12, %xmm1
    HLLE1   0
    HLLE1   8
    HLLE1   16
    HLLE1   24
    HLLE1   32
    jmp     .Lnext

.Lhllc:
    ucomisd %xmm14, %xmm12
    jae     .LcopyFL
    movsd   0(%rax), %xmm0
    movsd   8(%rax), %xmm1
    movsd   32(%rax), %xmm2
    movsd   0(%r11), %xmm3
    movsd   8(%r11), %xmm4
    movsd   32(%r11), %xmm5
    movapd  %xmm12, %xmm6
    subsd   %xmm1, %xmm6
    movapd  %xmm13, %xmm7
    subsd   %xmm4, %xmm7
    movapd  %xmm0, %xmm8
    mulsd   %xmm6, %xmm8
    movapd  %xmm3, %xmm9
    mulsd   %xmm7, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   %xmm4, %xmm10
    mulsd   %xmm7, %xmm10
    movapd  %xmm0, %xmm11
    mulsd   %xmm1, %xmm11
    mulsd   %xmm6, %xmm11
    subsd   %xmm11, %xmm10
    addsd   %xmm2, %xmm10
    subsd   %xmm5, %xmm10
    movapd  %xmm9, %xmm11
    subsd   %xmm8, %xmm11
    divsd   %xmm11, %xmm10
    movapd  %xmm10, %xmm11
    subsd   %xmm1, %xmm11
    mulsd   %xmm8, %xmm11
    addsd   %xmm2, %xmm11

    ucomisd %xmm14, %xmm10
    jae     .LKleft
    ucomisd %xmm14, %xmm13
    jae     .LKright
    jmp     .LcopyFR
.LKleft:
    movq    %rax, %rdx
    movapd  %xmm12, %xmm9
    leaq    0(%rsp), %rsi
    jmp     .LKcommon
.LKright:
    movq    %r11, %rdx
    movapd  %xmm13, %xmm9
    leaq    80(%rsp), %rsi
.LKcommon:
    movapd  %xmm9, %xmm8
    subsd   %xmm10, %xmm8
    movapd  %xmm9, %xmm7
    subsd   8(%rdx), %xmm7
    movsd   0(%rdx), %xmm0
    mulsd   %xmm7, %xmm0
    divsd   %xmm8, %xmm0
    movapd  %xmm0, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   0(%rdx), %xmm2
    mulsd   16(%rdx), %xmm2
    mulsd   %xmm7, %xmm2
    divsd   %xmm8, %xmm2
    movsd   0(%rdx), %xmm3
    mulsd   24(%rdx), %xmm3
    mulsd   %xmm7, %xmm3
    divsd   %xmm8, %xmm3
    movsd   32(%rsi), %xmm4
    mulsd   %xmm7, %xmm4
    divsd   %xmm8, %xmm4
    movapd  %xmm11, %xmm5
    mulsd   %xmm10, %xmm5
    movsd   32(%rdx), %xmm6
    mulsd   8(%rdx), %xmm6
    subsd   %xmm6, %xmm5
    divsd   %xmm8, %xmm5
    addsd   %xmm5, %xmm4
    HLLC1   %xmm0, 0
    HLLC1   %xmm1, 8
    HLLC1   %xmm2, 16
    HLLC1   %xmm3, 24
    HLLC1   %xmm4, 32
    jmp     .Lnext

.LcopyFL:
    movups  40(%rsp), %xmm0
    movups  %xmm0, 0(%r9)
    movups  56(%rsp), %xmm0
    movups  %xmm0, 16(%r9)
    movsd   72(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

.LcopyFR:
    movups  120(%rsp), %xmm0
    movups  %xmm0, 0(%r9)
    movups  136(%rsp), %xmm0
    movups  %xmm0, 16(%r9)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

.Lzero:
    movups  %xmm14, 0(%r9)
    movups  %xmm14, 16(%r9)
    movsd   %xmm14, 32(%r9)

.Lnext:
    addq    $56, %rax
    addq    $56, %r11
    addq    $40, %r9
    incq    %r10
    cmpq    %rdi, %r10
    jle     .Lloop

    addq    $168, %rsp
    ret
    .size spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits
