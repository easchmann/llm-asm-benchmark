    .text
    .globl spark_riemann
    .type spark_riemann, @function

# rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
# stack: UL 0..32, FL 40..72, UR 80..112, FR 120..152, cL 160, cR 168

.macro SIDE ptr, off, coff
    movsd   0(\ptr), %xmm0
    movsd   8(\ptr), %xmm1
    movsd   16(\ptr), %xmm2
    movsd   24(\ptr), %xmm3
    movsd   32(\ptr), %xmm4
    movsd   40(\ptr), %xmm5
    mulsd   %xmm4, %xmm5
    divsd   %xmm0, %xmm5
    sqrtsd  %xmm5, %xmm5
    movsd   %xmm5, \coff(%rsp)
    movapd  %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    movapd  %xmm2, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm3, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    movsd   .Lhalf(%rip), %xmm7
    mulsd   %xmm0, %xmm7
    mulsd   %xmm6, %xmm7
    addsd   48(\ptr), %xmm7
    movsd   %xmm0, \off(%rsp)
    movapd  %xmm0, %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm8, \off+8(%rsp)
    movsd   %xmm8, \off+40(%rsp)
    movapd  %xmm0, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, \off+16(%rsp)
    movapd  %xmm0, %xmm10
    mulsd   %xmm3, %xmm10
    movsd   %xmm10, \off+24(%rsp)
    movsd   %xmm7, \off+32(%rsp)
    movapd  %xmm8, %xmm11
    mulsd   %xmm1, %xmm11
    addsd   %xmm4, %xmm11
    movsd   %xmm11, \off+48(%rsp)
    movapd  %xmm8, %xmm11
    mulsd   %xmm2, %xmm11
    movsd   %xmm11, \off+56(%rsp)
    movapd  %xmm8, %xmm11
    mulsd   %xmm3, %xmm11
    movsd   %xmm11, \off+64(%rsp)
    movapd  %xmm7, %xmm11
    addsd   %xmm4, %xmm11
    mulsd   %xmm1, %xmm11
    movsd   %xmm11, \off+72(%rsp)
.endm

.macro TINYCHK addr
    movsd   \addr, %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     1f
    ucomisd %xmm15, %xmm0
    jb      .Lzero
1:
.endm

spark_riemann:
    subq    $184, %rsp
    movapd  %xmm0, %xmm15
    leaq    1(%rdi), %r10

.Lloop:
    TINYCHK 0(%rdx)
    TINYCHK 56(%rsi)
    TINYCHK 32(%rdx)
    TINYCHK 88(%rsi)

    SIDE    %rdx, 0, 160
    leaq    56(%rsi), %rax
    SIDE    %rax, 80, 168

    # wave speeds
    movsd   8(%rdx), %xmm0
    movapd  %xmm0, %xmm1
    subsd   160(%rsp), %xmm0
    addsd   160(%rsp), %xmm1
    movsd   64(%rsi), %xmm2
    movapd  %xmm2, %xmm3
    subsd   168(%rsp), %xmm2
    addsd   168(%rsp), %xmm3
    movapd  %xmm0, %xmm13
    minsd   %xmm2, %xmm13
    movapd  %xmm1, %xmm14
    maxsd   %xmm3, %xmm14

    testq   %r8, %r8
    jz      .Lhllc
    movq    (%rcx), %rax
    orq     8(%rcx), %rax
    jz      .Lhllc

    # HLLE
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm13
    ja      .LcopyFL
    ucomisd %xmm0, %xmm14
    jb      .LcopyFR
    movapd  %xmm14, %xmm12
    subsd   %xmm13, %xmm12
    movapd  %xmm14, %xmm11
    mulsd   %xmm13, %xmm11
    xorq    %r11, %r11
.Lhlle_loop:
    movsd   40(%rsp,%r11), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   120(%rsp,%r11), %xmm1
    mulsd   %xmm13, %xmm1
    subsd   %xmm1, %xmm0
    movsd   80(%rsp,%r11), %xmm2
    subsd   0(%rsp,%r11), %xmm2
    mulsd   %xmm11, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm12, %xmm0
    movsd   %xmm0, (%r9,%r11)
    addq    $8, %r11
    cmpq    $40, %r11
    jne     .Lhlle_loop
    jmp     .Lnext

.Lhllc:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm13
    jae     .LcopyFL
    movapd  %xmm14, %xmm1
    subsd   64(%rsi), %xmm1         # SR-uR
    movapd  %xmm13, %xmm2
    subsd   8(%rdx), %xmm2          # SL-uL
    movsd   88(%rsp), %xmm3         # rhoR*uR
    mulsd   %xmm1, %xmm3
    movsd   8(%rsp), %xmm4          # rhoL*uL
    mulsd   %xmm2, %xmm4
    subsd   %xmm4, %xmm3
    addsd   32(%rdx), %xmm3
    subsd   88(%rsi), %xmm3
    movsd   56(%rsi), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   0(%rdx), %xmm6
    mulsd   %xmm2, %xmm6
    movapd  %xmm5, %xmm4
    subsd   %xmm6, %xmm4
    divsd   %xmm4, %xmm3
    movapd  %xmm3, %xmm10           # qs
    movapd  %xmm10, %xmm4
    subsd   8(%rdx), %xmm4
    mulsd   %xmm4, %xmm6
    addsd   32(%rdx), %xmm6
    movapd  %xmm6, %xmm9            # ps

    ucomisd %xmm0, %xmm10
    jae     .Lleft
    ucomisd %xmm0, %xmm14
    jb      .LcopyFR
    leaq    56(%rsi), %rax
    movq    $80, %r11
    movapd  %xmm14, %xmm8
    jmp     .Lstar
.Lleft:
    movq    %rdx, %rax
    xorq    %r11, %r11
    movapd  %xmm13, %xmm8
.Lstar:
    movapd  %xmm8, %xmm7
    subsd   %xmm10, %xmm7           # S-qs
    movapd  %xmm8, %xmm6
    subsd   8(%rax), %xmm6
    divsd   %xmm7, %xmm6            # r
    movsd   0(%rax), %xmm0
    mulsd   %xmm6, %xmm0
    movapd  %xmm0, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   16(%rsp,%r11), %xmm2
    mulsd   %xmm6, %xmm2
    movsd   24(%rsp,%r11), %xmm3
    mulsd   %xmm6, %xmm3
    movsd   32(%rsp,%r11), %xmm4
    mulsd   %xmm6, %xmm4
    movapd  %xmm9, %xmm5
    mulsd   %xmm10, %xmm5
    movsd   32(%rax), %xmm11
    mulsd   8(%rax), %xmm11
    subsd   %xmm11, %xmm5
    divsd   %xmm7, %xmm5
    addsd   %xmm5, %xmm4

    subsd   0(%rsp,%r11), %xmm0
    mulsd   %xmm8, %xmm0
    addsd   40(%rsp,%r11), %xmm0
    movsd   %xmm0, 0(%r9)
    subsd   8(%rsp,%r11), %xmm1
    mulsd   %xmm8, %xmm1
    addsd   48(%rsp,%r11), %xmm1
    movsd   %xmm1, 8(%r9)
    subsd   16(%rsp,%r11), %xmm2
    mulsd   %xmm8, %xmm2
    addsd   56(%rsp,%r11), %xmm2
    movsd   %xmm2, 16(%r9)
    subsd   24(%rsp,%r11), %xmm3
    mulsd   %xmm8, %xmm3
    addsd   64(%rsp,%r11), %xmm3
    movsd   %xmm3, 24(%r9)
    subsd   32(%rsp,%r11), %xmm4
    mulsd   %xmm8, %xmm4
    addsd   72(%rsp,%r11), %xmm4
    movsd   %xmm4, 32(%r9)
    jmp     .Lnext

.LcopyFL:
    movupd  40(%rsp), %xmm0
    movupd  %xmm0, 0(%r9)
    movupd  56(%rsp), %xmm0
    movupd  %xmm0, 16(%r9)
    movsd   72(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

.LcopyFR:
    movupd  120(%rsp), %xmm0
    movupd  %xmm0, 0(%r9)
    movupd  136(%rsp), %xmm0
    movupd  %xmm0, 16(%r9)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

.Lzero:
    xorpd   %xmm0, %xmm0
    movupd  %xmm0, 0(%r9)
    movupd  %xmm0, 16(%r9)
    movsd   %xmm0, 32(%r9)

.Lnext:
    addq    $56, %rdx
    addq    $56, %rsi
    addq    $8, %rcx
    addq    $40, %r9
    decq    %r10
    jnz     .Lloop

    addq    $184, %rsp
    ret
    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
