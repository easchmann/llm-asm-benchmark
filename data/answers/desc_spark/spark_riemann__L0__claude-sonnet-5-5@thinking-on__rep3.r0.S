    .text
    .globl spark_riemann
    .type spark_riemann, @function

# Stack layout: UL 0, UR 40, FL 80, FR 120

.macro CHK mem, lbl
    movsd \mem, %xmm1
    ucomisd %xmm1, %xmm0
    jbe 1f
    ucomisd %xmm7, %xmm1
    ja \lbl
1:
.endm

.macro STATE p, uoff, foff, r, u, pr
    movsd 8(\p), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(\p), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm2
    movsd 24(\p), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm2
    movsd .LCh(%rip), %xmm5
    mulsd \r, %xmm5
    mulsd %xmm2, %xmm5
    addsd 48(\p), %xmm5
    movsd \r, \uoff(%rsp)
    movapd \r, %xmm1
    mulsd 8(\p), %xmm1
    movsd %xmm1, \uoff+8(%rsp)
    movapd \r, %xmm1
    mulsd 16(\p), %xmm1
    movsd %xmm1, \uoff+16(%rsp)
    movapd \r, %xmm1
    mulsd 24(\p), %xmm1
    movsd %xmm1, \uoff+24(%rsp)
    movsd %xmm5, \uoff+32(%rsp)
    movapd \r, %xmm1
    mulsd \u, %xmm1
    movsd %xmm1, \foff(%rsp)
    movapd %xmm1, %xmm2
    mulsd \u, %xmm2
    addsd \pr, %xmm2
    movsd %xmm2, \foff+8(%rsp)
    movapd %xmm1, %xmm2
    mulsd 16(\p), %xmm2
    movsd %xmm2, \foff+16(%rsp)
    movapd %xmm1, %xmm2
    mulsd 24(\p), %xmm2
    movsd %xmm2, \foff+24(%rsp)
    addsd \pr, %xmm5
    mulsd \u, %xmm5
    movsd %xmm5, \foff+32(%rsp)
.endm

.macro COPY off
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

.macro FOUT t, S, uoff, foff, o
    movapd %xmm1, \t
    subsd \uoff+\o(%rsp), \t
    mulsd \S, \t
    addsd \foff+\o(%rsp), \t
    movsd \t, \o(%r9)
.endm

.macro CASE uoff, foff, S, n, p, u, t
    movapd \S, %xmm14
    subsd %xmm2, %xmm14
    movsd \uoff(%rsp), %xmm1
    mulsd \n, %xmm1
    divsd %xmm14, %xmm1
    FOUT \t, \S, \uoff, \foff, 0
    mulsd %xmm2, %xmm1
    FOUT \t, \S, \uoff, \foff, 8
    movsd \uoff+16(%rsp), %xmm1
    mulsd \n, %xmm1
    divsd %xmm14, %xmm1
    FOUT \t, \S, \uoff, \foff, 16
    movsd \uoff+24(%rsp), %xmm1
    mulsd \n, %xmm1
    divsd %xmm14, %xmm1
    FOUT \t, \S, \uoff, \foff, 24
    movsd \uoff+32(%rsp), %xmm1
    mulsd \n, %xmm1
    divsd %xmm14, %xmm1
    movapd \p, %xmm11
    mulsd \u, %xmm11
    movapd %xmm15, \t
    mulsd %xmm2, \t
    subsd %xmm11, \t
    divsd %xmm14, \t
    addsd \t, %xmm1
    FOUT \t, \S, \uoff, \foff, 32
.endm

spark_riemann:
    subq $208, %rsp
    xorpd %xmm7, %xmm7
    leaq 1(%rdi), %rdi
    addq $56, %rsi
.Lloop:
    CHK (%rdx), .Lzero
    CHK (%rsi), .Lzero
    CHK 32(%rdx), .Lzero
    CHK 32(%rsi), .Lzero
    movsd (%rdx), %xmm10
    movsd (%rsi), %xmm11
    movsd 32(%rdx), %xmm12
    movsd 32(%rsi), %xmm13
    movsd 8(%rdx), %xmm3
    movsd 8(%rsi), %xmm4
    movsd 40(%rdx), %xmm1
    mulsd %xmm12, %xmm1
    divsd %xmm10, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd 40(%rsi), %xmm2
    mulsd %xmm13, %xmm2
    divsd %xmm11, %xmm2
    sqrtsd %xmm2, %xmm2
    movapd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    movapd %xmm4, %xmm6
    subsd %xmm2, %xmm6
    minsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm2
    maxsd %xmm2, %xmm1
    movapd %xmm5, %xmm8
    movapd %xmm1, %xmm9
    STATE %rdx, 0, 80, %xmm10, %xmm3, %xmm12
    STATE %rsi, 40, 120, %xmm11, %xmm4, %xmm13
    testq %r8, %r8
    jz .Lnonhyb
    cmpq $0, (%rcx)
    jne .Lhyb
    cmpq $0, 8(%rcx)
    jne .Lhyb
.Lnonhyb:
    ucomisd %xmm7, %xmm8
    jae .LcopyFL
    movapd %xmm11, %xmm2
    mulsd %xmm4, %xmm2
    movapd %xmm9, %xmm5
    subsd %xmm4, %xmm5
    movapd %xmm8, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm5, %xmm2
    movapd %xmm10, %xmm14
    mulsd %xmm3, %xmm14
    mulsd %xmm6, %xmm14
    subsd %xmm14, %xmm2
    addsd %xmm12, %xmm2
    subsd %xmm13, %xmm2
    movapd %xmm11, %xmm15
    mulsd %xmm5, %xmm15
    movapd %xmm10, %xmm14
    mulsd %xmm6, %xmm14
    subsd %xmm14, %xmm15
    divsd %xmm15, %xmm2
    movapd %xmm10, %xmm15
    mulsd %xmm6, %xmm15
    movapd %xmm2, %xmm14
    subsd %xmm3, %xmm14
    mulsd %xmm14, %xmm15
    addsd %xmm12, %xmm15
    ucomisd %xmm7, %xmm2
    jae .Lleft
    ucomisd %xmm7, %xmm9
    jae .Lright
    jmp .LcopyFR
.Lleft:
    CASE 0, 80, %xmm8, %xmm6, %xmm12, %xmm3, %xmm5
    jmp .Lnext
.Lright:
    CASE 40, 120, %xmm9, %xmm5, %xmm13, %xmm4, %xmm6
    jmp .Lnext
.Lhyb:
    ucomisd %xmm7, %xmm8
    ja .LcopyFL
    ucomisd %xmm9, %xmm7
    ja .LcopyFR
    movapd %xmm9, %xmm14
    mulsd %xmm8, %xmm14
    movapd %xmm9, %xmm15
    subsd %xmm8, %xmm15
    xorl %eax, %eax
.Lhl:
    movapd %xmm9, %xmm2
    mulsd 80(%rsp,%rax), %xmm2
    movapd %xmm8, %xmm5
    mulsd 120(%rsp,%rax), %xmm5
    subsd %xmm5, %xmm2
    movsd 40(%rsp,%rax), %xmm6
    subsd (%rsp,%rax), %xmm6
    mulsd %xmm14, %xmm6
    addsd %xmm6, %xmm2
    divsd %xmm15, %xmm2
    movsd %xmm2, (%r9,%rax)
    addq $8, %rax
    cmpq $40, %rax
    jb .Lhl
    jmp .Lnext
.LcopyFL:
    COPY 80
    jmp .Lnext
.LcopyFR:
    COPY 120
    jmp .Lnext
.Lzero:
    movsd %xmm7, (%r9)
    movsd %xmm7, 8(%r9)
    movsd %xmm7, 16(%r9)
    movsd %xmm7, 24(%r9)
    movsd %xmm7, 32(%r9)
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
.LCh:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
