    .text
    .globl spark_riemann
    .type spark_riemann, @function

# STATE base, Uoff, Foff : computes conserved vector and flux vector
.macro STATE base, uo, fo
    movsd   (\base), %xmm1
    movsd   8(\base), %xmm2
    movsd   16(\base), %xmm3
    movsd   24(\base), %xmm4
    movsd   32(\base), %xmm5
    movsd   half(%rip), %xmm12
    movsd   %xmm1, \uo(%rsp)
    movapd  %xmm1, %xmm6
    mulsd   %xmm2, %xmm6            # rho u
    movsd   %xmm6, \uo+8(%rsp)
    movsd   %xmm6, \fo(%rsp)
    movapd  %xmm1, %xmm7
    mulsd   %xmm3, %xmm7            # rho v
    movsd   %xmm7, \uo+16(%rsp)
    movapd  %xmm1, %xmm8
    mulsd   %xmm4, %xmm8            # rho w
    movsd   %xmm8, \uo+24(%rsp)
    movapd  %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm4, %xmm11
    mulsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm9
    mulsd   %xmm1, %xmm9
    mulsd   %xmm12, %xmm9
    addsd   48(\base), %xmm9        # E
    movsd   %xmm9, \uo+32(%rsp)
    movapd  %xmm6, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm5, %xmm10
    movsd   %xmm10, \fo+8(%rsp)
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, \fo+16(%rsp)
    movapd  %xmm1, %xmm6
    mulsd   %xmm2, %xmm6
    mulsd   %xmm4, %xmm6
    movsd   %xmm6, \fo+24(%rsp)
    addsd   %xmm5, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, \fo+32(%rsp)
.endm

# STAR base, Uoff, Foff, Soff
.macro STAR base, uo, fo, so
    movsd   8(\base), %xmm2
    movsd   176(%rsp), %xmm13
    movsd   192(%rsp), %xmm12
    movsd   \so(%rsp), %xmm14
    movapd  %xmm14, %xmm3
    subsd   %xmm2, %xmm3            # N
    movapd  %xmm14, %xmm4
    subsd   %xmm13, %xmm4           # D
    movsd   (\base), %xmm1
    mulsd   %xmm3, %xmm1
    divsd   %xmm4, %xmm1            # m
    movapd  %xmm1, %xmm5
    subsd   \uo(%rsp), %xmm5
    mulsd   %xmm14, %xmm5
    addsd   \fo(%rsp), %xmm5
    movsd   %xmm5, (%r9)
    movapd  %xmm1, %xmm5
    mulsd   %xmm13, %xmm5
    subsd   \uo+8(%rsp), %xmm5
    mulsd   %xmm14, %xmm5
    addsd   \fo+8(%rsp), %xmm5
    movsd   %xmm5, 8(%r9)
    movapd  %xmm1, %xmm5
    mulsd   16(\base), %xmm5
    subsd   \uo+16(%rsp), %xmm5
    mulsd   %xmm14, %xmm5
    addsd   \fo+16(%rsp), %xmm5
    movsd   %xmm5, 16(%r9)
    movapd  %xmm1, %xmm5
    mulsd   24(\base), %xmm5
    subsd   \uo+24(%rsp), %xmm5
    mulsd   %xmm14, %xmm5
    addsd   \fo+24(%rsp), %xmm5
    movsd   %xmm5, 24(%r9)
    movsd   \uo+32(%rsp), %xmm5
    mulsd   %xmm3, %xmm5
    movapd  %xmm12, %xmm6
    mulsd   %xmm13, %xmm6
    addsd   %xmm6, %xmm5
    movsd   32(\base), %xmm6
    mulsd   %xmm2, %xmm6
    subsd   %xmm6, %xmm5
    divsd   %xmm4, %xmm5
    subsd   \uo+32(%rsp), %xmm5
    mulsd   %xmm14, %xmm5
    addsd   \fo+32(%rsp), %xmm5
    movsd   %xmm5, 32(%r9)
.endm

spark_riemann:
    sub     $200, %rsp
    movsd   %xmm0, 184(%rsp)
    mov     %rdx, %r11              # L cell pointer (qp, cell f-1)
    lea     56(%rsi), %rax          # R cell pointer (qm, cell f)
    xor     %r10d, %r10d
.Lloop:
    movsd   184(%rsp), %xmm15
    xorpd   %xmm0, %xmm0
    movsd   (%r11), %xmm1
    ucomisd %xmm1, %xmm15
    ja      .Lzero
    movsd   32(%r11), %xmm1
    ucomisd %xmm1, %xmm15
    ja      .Lzero
    movsd   (%rax), %xmm1
    ucomisd %xmm1, %xmm15
    ja      .Lzero
    movsd   32(%rax), %xmm1
    ucomisd %xmm1, %xmm15
    ja      .Lzero

    STATE   %r11, 0, 40
    STATE   %rax, 80, 120

    # wave speeds
    movsd   40(%r11), %xmm1
    mulsd   32(%r11), %xmm1
    divsd   (%r11), %xmm1
    sqrtsd  %xmm1, %xmm1            # cL
    movsd   40(%rax), %xmm2
    mulsd   32(%rax), %xmm2
    divsd   (%rax), %xmm2
    sqrtsd  %xmm2, %xmm2            # cR
    movsd   8(%r11), %xmm3
    movsd   8(%rax), %xmm4
    movapd  %xmm3, %xmm5
    subsd   %xmm1, %xmm5            # uL-cL
    addsd   %xmm1, %xmm3            # uL+cL
    movapd  %xmm4, %xmm6
    subsd   %xmm2, %xmm6            # uR-cR
    addsd   %xmm2, %xmm4            # uR+cR
    minsd   %xmm6, %xmm5
    maxsd   %xmm4, %xmm3
    movsd   %xmm5, 160(%rsp)        # SL
    movsd   %xmm3, 168(%rsp)        # SR

    test    %r8, %r8
    jz      .Lhllc
    mov     (%rcx,%r10,8), %rdx
    or      8(%rcx,%r10,8), %rdx
    jz      .Lhllc

    # HLLE
    movsd   160(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    ja      .LcopyL
    movsd   168(%rsp), %xmm1
    ucomisd %xmm1, %xmm0
    ja      .LcopyR
    movsd   168(%rsp), %xmm13       # SR
    movsd   160(%rsp), %xmm14       # SL
    movapd  %xmm13, %xmm12
    mulsd   %xmm14, %xmm12          # SR*SL
    movapd  %xmm13, %xmm11
    subsd   %xmm14, %xmm11          # SR-SL
    xor     %edx, %edx
.Lelp:
    movsd   40(%rsp,%rdx), %xmm1
    mulsd   %xmm13, %xmm1
    movsd   120(%rsp,%rdx), %xmm2
    mulsd   %xmm14, %xmm2
    subsd   %xmm2, %xmm1
    movsd   80(%rsp,%rdx), %xmm3
    subsd   (%rsp,%rdx), %xmm3
    mulsd   %xmm12, %xmm3
    addsd   %xmm3, %xmm1
    divsd   %xmm11, %xmm1
    movsd   %xmm1, (%r9,%rdx)
    add     $8, %rdx
    cmp     $40, %rdx
    jb      .Lelp
    jmp     .Lnext

.Lhllc:
    movsd   160(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    jae     .LcopyL
    # q*
    movsd   168(%rsp), %xmm2        # SR
    movsd   (%r11), %xmm7           # rhoL
    movsd   8(%r11), %xmm8          # uL
    movsd   (%rax), %xmm9           # rhoR
    movsd   8(%rax), %xmm10         # uR
    subsd   %xmm8, %xmm1            # NL = SL-uL
    subsd   %xmm10, %xmm2           # NR = SR-uR
    movapd  %xmm7, %xmm3
    mulsd   %xmm1, %xmm3            # rhoL*NL
    movapd  %xmm9, %xmm4
    mulsd   %xmm2, %xmm4            # rhoR*NR
    movapd  %xmm9, %xmm5
    mulsd   %xmm10, %xmm5
    mulsd   %xmm2, %xmm5
    movapd  %xmm7, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    addsd   32(%r11), %xmm5
    subsd   32(%rax), %xmm5
    subsd   %xmm3, %xmm4            # den
    divsd   %xmm4, %xmm5            # q*
    movsd   %xmm5, 176(%rsp)
    subsd   %xmm8, %xmm5            # q-uL
    mulsd   %xmm3, %xmm5
    addsd   32(%r11), %xmm5         # p*
    movsd   %xmm5, 192(%rsp)
    movsd   176(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    jae     .LstarL
    movsd   168(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    jae     .LstarR
    jmp     .LcopyR

.LstarL:
    STAR    %r11, 0, 40, 160
    jmp     .Lnext
.LstarR:
    STAR    %rax, 80, 120, 168
    jmp     .Lnext

.LcopyL:
    movsd   40(%rsp), %xmm1
    movsd   48(%rsp), %xmm2
    movsd   56(%rsp), %xmm3
    movsd   64(%rsp), %xmm4
    movsd   72(%rsp), %xmm5
    jmp     .Lstore
.LcopyR:
    movsd   120(%rsp), %xmm1
    movsd   128(%rsp), %xmm2
    movsd   136(%rsp), %xmm3
    movsd   144(%rsp), %xmm4
    movsd   152(%rsp), %xmm5
    jmp     .Lstore
.Lzero:
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3
    xorpd   %xmm4, %xmm4
    xorpd   %xmm5, %xmm5
.Lstore:
    movsd   %xmm1, (%r9)
    movsd   %xmm2, 8(%r9)
    movsd   %xmm3, 16(%r9)
    movsd   %xmm4, 24(%r9)
    movsd   %xmm5, 32(%r9)
.Lnext:
    add     $56, %r11
    add     $56, %rax
    add     $40, %r9
    inc     %r10
    cmp     %rdi, %r10
    jle     .Lloop
    add     $200, %rsp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
half:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
