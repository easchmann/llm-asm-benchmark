    .text
    .globl spark_riemann
    .type spark_riemann, @function

# side macro: compute U (at off) and F (at off+40) for state at base
.macro SIDE base, off
    movsd   0(\base), %xmm8
    movsd   8(\base), %xmm9
    movsd   16(\base), %xmm10
    movsd   24(\base), %xmm11
    movsd   32(\base), %xmm12
    movsd   %xmm8, \off(%rsp)
    movapd  %xmm8, %xmm13
    mulsd   %xmm9, %xmm13
    movsd   %xmm13, \off+8(%rsp)
    movsd   %xmm13, \off+40(%rsp)
    movapd  %xmm8, %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, \off+16(%rsp)
    movapd  %xmm8, %xmm0
    mulsd   %xmm11, %xmm0
    movsd   %xmm0, \off+24(%rsp)
    movapd  %xmm13, %xmm0
    mulsd   %xmm9, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, \off+48(%rsp)
    movapd  %xmm13, %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, \off+56(%rsp)
    movapd  %xmm13, %xmm0
    mulsd   %xmm11, %xmm0
    movsd   %xmm0, \off+64(%rsp)
    movapd  %xmm9, %xmm0
    mulsd   %xmm9, %xmm0
    movapd  %xmm10, %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm11, %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lhalf(%rip), %xmm1
    mulsd   %xmm8, %xmm1
    mulsd   %xmm1, %xmm0
    addsd   48(\base), %xmm0
    movsd   %xmm0, \off+32(%rsp)
    addsd   %xmm12, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   %xmm0, \off+72(%rsp)
.endm

.macro CHK mem
    movsd   \mem, %xmm0
    movapd  %xmm15, %xmm1
    cmpltsd %xmm0, %xmm1        # 0 < v
    movapd  %xmm0, %xmm2
    cmpltsd %xmm14, %xmm2       # v < tiny
    andpd   %xmm2, %xmm1
    orpd    %xmm1, %xmm13
.endm

.macro COPYF off
    movupd  \off(%rsp), %xmm0
    movupd  %xmm0, (%r9)
    movupd  \off+16(%rsp), %xmm0
    movupd  %xmm0, 16(%r9)
    movsd   \off+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
.endm

.macro HLLCOUT reg, k
    subsd   \k(%rdx), \reg
    mulsd   %xmm12, \reg
    addsd   40+\k(%rdx), \reg
    movsd   \reg, \k(%r9)
.endm

spark_riemann:
    subq    $184, %rsp
    movsd   %xmm0, 160(%rsp)
    movq    %r8, 168(%rsp)
    leaq    1(%rdi), %rax
    movq    %rdx, %r10
    leaq    56(%rsi), %r11

.Lloop:
    xorpd   %xmm15, %xmm15
    movsd   160(%rsp), %xmm14
    xorpd   %xmm13, %xmm13
    CHK     0(%r10)
    CHK     0(%r11)
    CHK     32(%r10)
    CHK     32(%r11)
    movq    %xmm13, %rdx
    testq   %rdx, %rdx
    jnz     .Lzero

    # sound speeds
    movsd   40(%r10), %xmm1
    mulsd   32(%r10), %xmm1
    divsd   0(%r10), %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   40(%r11), %xmm2
    mulsd   32(%r11), %xmm2
    divsd   0(%r11), %xmm2
    sqrtsd  %xmm2, %xmm2
    movsd   8(%r10), %xmm3          # uL
    movsd   8(%r11), %xmm4          # uR
    movapd  %xmm3, %xmm5
    subsd   %xmm1, %xmm5
    movapd  %xmm4, %xmm6
    subsd   %xmm2, %xmm6
    minsd   %xmm6, %xmm5            # SL
    movapd  %xmm3, %xmm6
    addsd   %xmm1, %xmm6
    movapd  %xmm4, %xmm7
    addsd   %xmm2, %xmm7
    maxsd   %xmm7, %xmm6            # SR

    SIDE    %r10, 0
    SIDE    %r11, 80

    cmpq    $0, 168(%rsp)
    je      .Lhllc
    movq    (%rcx), %rdx
    orq     8(%rcx), %rdx
    jz      .Lhllc

    # HLLE
    ucomisd %xmm15, %xmm5
    ja      .LcopyL
    ucomisd %xmm15, %xmm6
    jb      .LcopyR
    movapd  %xmm6, %xmm7
    mulsd   %xmm5, %xmm7            # SR*SL
    movapd  %xmm6, %xmm8
    subsd   %xmm5, %xmm8            # SR-SL
.irp k,0,8,16,24,32
    movsd   40+\k(%rsp), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   120+\k(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    subsd   %xmm1, %xmm0
    movsd   80+\k(%rsp), %xmm1
    subsd   \k(%rsp), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm8, %xmm0
    movsd   %xmm0, \k(%r9)
.endr
    jmp     .Lnext

.Lhllc:
    ucomisd %xmm15, %xmm5
    jae     .LcopyL
    movapd  %xmm6, %xmm7
    subsd   %xmm4, %xmm7            # SR-uR
    movapd  %xmm5, %xmm8
    subsd   %xmm3, %xmm8            # SL-uL
    movsd   88(%rsp), %xmm9         # rhoR*uR
    mulsd   %xmm7, %xmm9
    movsd   8(%rsp), %xmm10         # rhoL*uL
    mulsd   %xmm8, %xmm10
    subsd   %xmm10, %xmm9
    addsd   32(%r10), %xmm9
    subsd   32(%r11), %xmm9
    movsd   0(%r11), %xmm10
    mulsd   %xmm7, %xmm10
    movsd   0(%r10), %xmm11
    mulsd   %xmm8, %xmm11           # rhoL*(SL-uL)
    subsd   %xmm11, %xmm10
    divsd   %xmm10, %xmm9           # qs
    movapd  %xmm9, %xmm12
    subsd   %xmm3, %xmm12
    mulsd   %xmm12, %xmm11
    addsd   32(%r10), %xmm11        # ps

    ucomisd %xmm15, %xmm9
    jae     .LchooseL
    ucomisd %xmm15, %xmm6
    jae     .LchooseR
    jmp     .LcopyR

.LchooseL:
    movq    %r10, %rsi
    movq    %rsp, %rdx
    movapd  %xmm5, %xmm12
    jmp     .Lstar
.LchooseR:
    movq    %r11, %rsi
    leaq    80(%rsp), %rdx
    movapd  %xmm6, %xmm12
.Lstar:
    movapd  %xmm12, %xmm13
    subsd   8(%rsi), %xmm13         # S-uK
    movapd  %xmm12, %xmm14
    subsd   %xmm9, %xmm14           # d
    movsd   (%rsi), %xmm0
    mulsd   %xmm13, %xmm0
    divsd   %xmm14, %xmm0           # Us0
    movapd  %xmm0, %xmm1
    mulsd   %xmm9, %xmm1            # Us1
    movsd   16(%rdx), %xmm2
    mulsd   %xmm13, %xmm2
    divsd   %xmm14, %xmm2           # Us2
    movsd   24(%rdx), %xmm3
    mulsd   %xmm13, %xmm3
    divsd   %xmm14, %xmm3           # Us3
    movsd   32(%rdx), %xmm4
    mulsd   %xmm13, %xmm4
    divsd   %xmm14, %xmm4
    movapd  %xmm11, %xmm7
    mulsd   %xmm9, %xmm7
    movsd   32(%rsi), %xmm8
    mulsd   8(%rsi), %xmm8
    subsd   %xmm8, %xmm7
    divsd   %xmm14, %xmm7
    addsd   %xmm7, %xmm4            # Us4
    HLLCOUT %xmm0, 0
    HLLCOUT %xmm1, 8
    HLLCOUT %xmm2, 16
    HLLCOUT %xmm3, 24
    HLLCOUT %xmm4, 32
    jmp     .Lnext

.LcopyL:
    COPYF   40
    jmp     .Lnext
.LcopyR:
    COPYF   120
    jmp     .Lnext

.Lzero:
    xorpd   %xmm0, %xmm0
    movupd  %xmm0, (%r9)
    movupd  %xmm0, 16(%r9)
    movsd   %xmm0, 32(%r9)

.Lnext:
    addq    $56, %r10
    addq    $56, %r11
    addq    $8, %rcx
    addq    $40, %r9
    decq    %rax
    jnz     .Lloop

    addq    $184, %rsp
    ret
    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
