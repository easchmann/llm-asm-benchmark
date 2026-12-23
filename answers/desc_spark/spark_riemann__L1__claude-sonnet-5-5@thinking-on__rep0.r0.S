    .text
    .globl spark_riemann
    .type spark_riemann, @function

# Stack frame: FL 0, FR 40, UL 80, UR 120, tiny 200

.macro CHK addr
    movsd \addr, %xmm1
    pxor %xmm15, %xmm15
    ucomisd %xmm15, %xmm1
    jbe 1f
    ucomisd 200(%rsp), %xmm1
    jb .Lzero
1:
.endm

.macro EN rho, u, v, w, E, re
    movapd \u, \E
    mulsd \u, \E
    movapd \v, %xmm15
    mulsd \v, %xmm15
    addsd %xmm15, \E
    movapd \w, %xmm15
    mulsd \w, %xmm15
    addsd %xmm15, \E
    mulsd \rho, \E
    mulsd .Lhalf(%rip), \E
    addsd \re, \E
.endm

.macro SIDE rho, u, v, w, p, E, uo, fo
    movapd \rho, %xmm15
    mulsd \u, %xmm15
    movsd \rho, \uo(%rsp)
    movsd %xmm15, \uo+8(%rsp)
    movsd %xmm15, \fo(%rsp)
    mulsd \u, %xmm15
    addsd \p, %xmm15
    movsd %xmm15, \fo+8(%rsp)
    movapd \rho, %xmm15
    mulsd \v, %xmm15
    movsd %xmm15, \uo+16(%rsp)
    mulsd \u, %xmm15
    movsd %xmm15, \fo+16(%rsp)
    movapd \rho, %xmm15
    mulsd \w, %xmm15
    movsd %xmm15, \uo+24(%rsp)
    mulsd \u, %xmm15
    movsd %xmm15, \fo+24(%rsp)
    movsd \E, \uo+32(%rsp)
    movapd \E, %xmm15
    addsd \p, %xmm15
    mulsd \u, %xmm15
    movsd %xmm15, \fo+32(%rsp)
.endm

.macro COPYF off
    movsd \off(%rsp), %xmm1
    movsd %xmm1, (%r9)
    movsd \off+8(%rsp), %xmm1
    movsd %xmm1, 8(%r9)
    movsd \off+16(%rsp), %xmm1
    movsd %xmm1, 16(%r9)
    movsd \off+24(%rsp), %xmm1
    movsd %xmm1, 24(%r9)
    movsd \off+32(%rsp), %xmm1
    movsd %xmm1, 32(%r9)
.endm

.macro HK k
    movsd \k(%rsp), %xmm1
    mulsd %xmm14, %xmm1
    movsd 40+\k(%rsp), %xmm2
    mulsd %xmm13, %xmm2
    subsd %xmm2, %xmm1
    movsd 120+\k(%rsp), %xmm2
    subsd 80+\k(%rsp), %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm12, %xmm1
    movsd %xmm1, \k(%r9)
.endm

.macro STAR S, rho, u, p, E, fo, uo
    movapd \S, %xmm9
    subsd %xmm3, %xmm9
    movapd \S, %xmm10
    subsd \u, %xmm10
    movapd \rho, %xmm0
    mulsd %xmm10, %xmm0
    divsd %xmm9, %xmm0
    movapd %xmm0, %xmm15
    subsd \uo(%rsp), %xmm15
    mulsd \S, %xmm15
    addsd \fo(%rsp), %xmm15
    movsd %xmm15, (%r9)
    movapd %xmm0, %xmm15
    mulsd %xmm3, %xmm15
    subsd \uo+8(%rsp), %xmm15
    mulsd \S, %xmm15
    addsd \fo+8(%rsp), %xmm15
    movsd %xmm15, 8(%r9)
    movsd \uo+16(%rsp), %xmm15
    mulsd %xmm10, %xmm15
    divsd %xmm9, %xmm15
    subsd \uo+16(%rsp), %xmm15
    mulsd \S, %xmm15
    addsd \fo+16(%rsp), %xmm15
    movsd %xmm15, 16(%r9)
    movsd \uo+24(%rsp), %xmm15
    mulsd %xmm10, %xmm15
    divsd %xmm9, %xmm15
    subsd \uo+24(%rsp), %xmm15
    mulsd \S, %xmm15
    addsd \fo+24(%rsp), %xmm15
    movsd %xmm15, 24(%r9)
    movapd \E, %xmm15
    mulsd %xmm10, %xmm15
    divsd %xmm9, %xmm15
    movapd %xmm4, %xmm0
    mulsd %xmm3, %xmm0
    movapd \p, %xmm10
    mulsd \u, %xmm10
    subsd %xmm10, %xmm0
    divsd %xmm9, %xmm0
    addsd %xmm0, %xmm15
    subsd \uo+32(%rsp), %xmm15
    mulsd \S, %xmm15
    addsd \fo+32(%rsp), %xmm15
    movsd %xmm15, 32(%r9)
.endm

spark_riemann:
    subq $208, %rsp
    movsd %xmm0, 200(%rsp)
    leaq 1(%rdi), %rdi
.Lloop:
    CHK 0(%rdx)
    CHK 32(%rdx)
    CHK 56(%rsi)
    CHK 88(%rsi)

    movsd 0(%rdx), %xmm1
    movsd 8(%rdx), %xmm2
    movsd 16(%rdx), %xmm3
    movsd 24(%rdx), %xmm4
    movsd 32(%rdx), %xmm5
    movsd 56(%rsi), %xmm7
    movsd 64(%rsi), %xmm8
    movsd 72(%rsi), %xmm9
    movsd 80(%rsi), %xmm10
    movsd 88(%rsi), %xmm11

    movsd 40(%rdx), %xmm13
    mulsd %xmm5, %xmm13
    divsd %xmm1, %xmm13
    sqrtsd %xmm13, %xmm13
    movsd 96(%rsi), %xmm14
    mulsd %xmm11, %xmm14
    divsd %xmm7, %xmm14
    sqrtsd %xmm14, %xmm14

    movapd %xmm2, %xmm15
    subsd %xmm13, %xmm15
    movapd %xmm8, %xmm6
    subsd %xmm14, %xmm6
    minsd %xmm6, %xmm15
    addsd %xmm2, %xmm13
    addsd %xmm8, %xmm14
    maxsd %xmm13, %xmm14
    movapd %xmm15, %xmm13

    EN %xmm1, %xmm2, %xmm3, %xmm4, %xmm6, 48(%rdx)
    EN %xmm7, %xmm8, %xmm9, %xmm10, %xmm12, 104(%rsi)

    SIDE %xmm1, %xmm2, %xmm3, %xmm4, %xmm5, %xmm6, 80, 0
    SIDE %xmm7, %xmm8, %xmm9, %xmm10, %xmm11, %xmm12, 120, 40

    testq %r8, %r8
    jz .Lhllc
    cmpq $0, (%rcx)
    jne .Lhlle
    cmpq $0, 8(%rcx)
    jne .Lhlle
.Lhllc:
    pxor %xmm15, %xmm15
    ucomisd %xmm15, %xmm13
    jae .LcopyL
    movapd %xmm14, %xmm9
    subsd %xmm8, %xmm9
    movapd %xmm13, %xmm10
    subsd %xmm2, %xmm10
    movapd %xmm7, %xmm3
    mulsd %xmm9, %xmm3
    movapd %xmm1, %xmm4
    mulsd %xmm10, %xmm4
    movapd %xmm3, %xmm0
    subsd %xmm4, %xmm0
    movsd 40(%rsp), %xmm3
    mulsd %xmm9, %xmm3
    movsd 0(%rsp), %xmm4
    mulsd %xmm10, %xmm4
    subsd %xmm4, %xmm3
    addsd %xmm5, %xmm3
    subsd %xmm11, %xmm3
    divsd %xmm0, %xmm3
    movapd %xmm1, %xmm4
    mulsd %xmm10, %xmm4
    movapd %xmm3, %xmm0
    subsd %xmm2, %xmm0
    mulsd %xmm0, %xmm4
    addsd %xmm5, %xmm4
    pxor %xmm15, %xmm15
    ucomisd %xmm15, %xmm3
    jae .LchL
    ucomisd %xmm15, %xmm14
    jae .LchR
    COPYF 40
    jmp .Lnext
.LchL:
    STAR %xmm13, %xmm1, %xmm2, %xmm5, %xmm6, 0, 80
    jmp .Lnext
.LchR:
    STAR %xmm14, %xmm7, %xmm8, %xmm11, %xmm12, 40, 120
    jmp .Lnext

.Lhlle:
    pxor %xmm15, %xmm15
    ucomisd %xmm15, %xmm13
    ja .LcopyL
    ucomisd %xmm15, %xmm14
    jb .LcopyR
    movapd %xmm14, %xmm11
    mulsd %xmm13, %xmm11
    movapd %xmm14, %xmm12
    subsd %xmm13, %xmm12
    HK 0
    HK 8
    HK 16
    HK 24
    HK 32
    jmp .Lnext

.LcopyL:
    COPYF 0
    jmp .Lnext
.LcopyR:
    COPYF 40
    jmp .Lnext
.Lzero:
    pxor %xmm1, %xmm1
    movsd %xmm1, (%r9)
    movsd %xmm1, 8(%r9)
    movsd %xmm1, 16(%r9)
    movsd %xmm1, 24(%r9)
    movsd %xmm1, 32(%r9)
.Lnext:
    addq $56, %rdx
    addq $56, %rsi
    addq $8, %rcx
    addq $40, %r9
    decq %rdi
    jnz .Lloop
    addq $208, %rsp
    ret
    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
