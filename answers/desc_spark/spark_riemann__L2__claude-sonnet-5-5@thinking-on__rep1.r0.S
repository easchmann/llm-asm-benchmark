    .text
    .globl spark_riemann
    .type spark_riemann, @function

# Stack layout: UL 0, UR 40, FL 80, FR 120, cL 160, cR 168, half 192

.macro SIDE p, uo, fo, co
    movsd 0(\p), %xmm0
    movsd 8(\p), %xmm1
    movsd 16(\p), %xmm2
    movsd 24(\p), %xmm3
    movsd 32(\p), %xmm4
    movsd 40(\p), %xmm5
    movsd 48(\p), %xmm6
    mulsd %xmm4, %xmm5
    divsd %xmm0, %xmm5
    sqrtsd %xmm5, %xmm5
    movsd %xmm5, \co(%rsp)
    movsd %xmm0, \uo(%rsp)
    movaps %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, \uo+8(%rsp)
    movaps %xmm0, %xmm8
    mulsd %xmm2, %xmm8
    movsd %xmm8, \uo+16(%rsp)
    movaps %xmm0, %xmm8
    mulsd %xmm3, %xmm8
    movsd %xmm8, \uo+24(%rsp)
    movaps %xmm1, %xmm9
    mulsd %xmm1, %xmm9
    movaps %xmm2, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9
    movaps %xmm3, %xmm11
    mulsd %xmm3, %xmm11
    addsd %xmm11, %xmm9
    mulsd %xmm0, %xmm9
    mulsd 192(%rsp), %xmm9
    addsd %xmm6, %xmm9
    movsd %xmm9, \uo+32(%rsp)
    # fluxes
    movsd %xmm7, \fo(%rsp)
    movaps %xmm7, %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm4, %xmm10
    movsd %xmm10, \fo+8(%rsp)
    movaps %xmm7, %xmm10
    mulsd %xmm2, %xmm10
    movsd %xmm10, \fo+16(%rsp)
    movaps %xmm7, %xmm10
    mulsd %xmm3, %xmm10
    movsd %xmm10, \fo+24(%rsp)
    addsd %xmm4, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, \fo+32(%rsp)
.endm

.macro FIN k, uo, fo
    subsd \uo+8*\k(%rsp), %xmm4
    mulsd %xmm12, %xmm4
    addsd \fo+8*\k(%rsp), %xmm4
    movsd %xmm4, 8*\k(%r9)
.endm

.macro STAR p, uo, fo
    movsd 0(\p), %xmm0
    movsd 8(\p), %xmm6
    movaps %xmm12, %xmm1
    subsd %xmm6, %xmm1
    movaps %xmm12, %xmm2
    subsd %xmm10, %xmm2
    movaps %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    divsd %xmm2, %xmm3
    movaps %xmm3, %xmm4
    FIN 0, \uo, \fo
    movaps %xmm3, %xmm4
    mulsd %xmm10, %xmm4
    FIN 1, \uo, \fo
    movaps %xmm3, %xmm4
    mulsd 16(\p), %xmm4
    FIN 2, \uo, \fo
    movaps %xmm3, %xmm4
    mulsd 24(\p), %xmm4
    FIN 3, \uo, \fo
    movsd \uo+32(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    movaps %xmm11, %xmm5
    mulsd %xmm10, %xmm5
    addsd %xmm5, %xmm4
    movsd 32(\p), %xmm5
    mulsd %xmm6, %xmm5
    subsd %xmm5, %xmm4
    divsd %xmm2, %xmm4
    FIN 4, \uo, \fo
.endm

.macro HK k
    movsd 80+8*\k(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 120+8*\k(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 40+8*\k(%rsp), %xmm2
    subsd 8*\k(%rsp), %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, 8*\k(%r9)
.endm

spark_riemann:
    sub $200, %rsp
    movaps %xmm0, %xmm15
    mov $0x3fe0000000000000, %rax
    mov %rax, 192(%rsp)
    mov %rdx, %rax
    lea 56(%rsi), %r10
    lea 1(%rdi), %r11
.Lloop:
    movsd 0(%rax), %xmm0
    ucomisd %xmm15, %xmm0
    jb .Lzero
    movsd 32(%rax), %xmm0
    ucomisd %xmm15, %xmm0
    jb .Lzero
    movsd 0(%r10), %xmm0
    ucomisd %xmm15, %xmm0
    jb .Lzero
    movsd 32(%r10), %xmm0
    ucomisd %xmm15, %xmm0
    jb .Lzero

    SIDE %rax, 0, 80, 160
    SIDE %r10, 40, 120, 168

    movsd 8(%rax), %xmm0
    movsd 160(%rsp), %xmm1
    movsd 8(%r10), %xmm2
    movsd 168(%rsp), %xmm3
    movaps %xmm0, %xmm4
    subsd %xmm1, %xmm4
    movaps %xmm2, %xmm5
    subsd %xmm3, %xmm5
    minsd %xmm5, %xmm4
    movaps %xmm4, %xmm8
    addsd %xmm1, %xmm0
    addsd %xmm3, %xmm2
    maxsd %xmm2, %xmm0
    movaps %xmm0, %xmm9

    test %r8, %r8
    jz .Lhllc
    mov (%rcx), %rsi
    or 8(%rcx), %rsi
    jz .Lhllc

    xorps %xmm5, %xmm5
    ucomisd %xmm5, %xmm8
    ja .LcopyFL
    ucomisd %xmm5, %xmm9
    jb .LcopyFR
    movaps %xmm9, %xmm10
    subsd %xmm8, %xmm10
    movaps %xmm9, %xmm11
    mulsd %xmm8, %xmm11
    HK 0
    HK 1
    HK 2
    HK 3
    HK 4
    jmp .Lnext

.Lhllc:
    xorps %xmm5, %xmm5
    ucomisd %xmm5, %xmm8
    jae .LcopyFL
    movsd 0(%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 32(%rax), %xmm2
    movsd 0(%r10), %xmm3
    movsd 8(%r10), %xmm4
    movsd 32(%r10), %xmm5
    movaps %xmm8, %xmm6
    subsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    movaps %xmm9, %xmm7
    subsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7
    movaps %xmm4, %xmm13
    mulsd %xmm7, %xmm13
    movaps %xmm1, %xmm14
    mulsd %xmm6, %xmm14
    subsd %xmm14, %xmm13
    addsd %xmm2, %xmm13
    subsd %xmm5, %xmm13
    subsd %xmm6, %xmm7
    divsd %xmm7, %xmm13
    movaps %xmm13, %xmm10
    movaps %xmm10, %xmm11
    subsd %xmm1, %xmm11
    mulsd %xmm6, %xmm11
    addsd %xmm2, %xmm11
    xorps %xmm5, %xmm5
    ucomisd %xmm5, %xmm10
    jb .Lright
    movaps %xmm8, %xmm12
    STAR %rax, 0, 80
    jmp .Lnext
.Lright:
    ucomisd %xmm5, %xmm9
    jb .LcopyFR
    movaps %xmm9, %xmm12
    STAR %r10, 40, 120
    jmp .Lnext

.LcopyFL:
    lea 80(%rsp), %rsi
    jmp .Ldocopy
.LcopyFR:
    lea 120(%rsp), %rsi
.Ldocopy:
    movsd 0(%rsi), %xmm0
    movsd %xmm0, 0(%r9)
    movsd 8(%rsi), %xmm0
    movsd %xmm0, 8(%r9)
    movsd 16(%rsi), %xmm0
    movsd %xmm0, 16(%r9)
    movsd 24(%rsi), %xmm0
    movsd %xmm0, 24(%r9)
    movsd 32(%rsi), %xmm0
    movsd %xmm0, 32(%r9)
    jmp .Lnext

.Lzero:
    xorps %xmm0, %xmm0
    movsd %xmm0, 0(%r9)
    movsd %xmm0, 8(%r9)
    movsd %xmm0, 16(%r9)
    movsd %xmm0, 24(%r9)
    movsd %xmm0, 32(%r9)

.Lnext:
    add $56, %rax
    add $56, %r10
    add $8, %rcx
    add $40, %r9
    dec %r11
    jnz .Lloop
    add $200, %rsp
    ret
    .size spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits
