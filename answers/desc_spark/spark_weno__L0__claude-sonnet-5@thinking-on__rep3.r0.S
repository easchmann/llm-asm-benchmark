/* x86-64 AT&T syntax, SysV ABI, SSE2 only. */

.section .rodata
.align 8
c1:      .double 1.0
c2:      .double 2.0
c3:      .double 3.0
c4:      .double 4.0
c13_12:  .double 1.0833333333333333
c025:    .double 0.25
eps:     .double 1e-36
c01:     .double 0.1
c06:     .double 0.6
c03:     .double 0.3
c2_6:    .double 0.3333333333333333
cm7_6:   .double -1.1666666666666667
c11_6:   .double 1.8333333333333333
cm1_6:   .double -0.16666666666666666
c5_6:    .double 0.8333333333333334

.text

/*
 * Computes raw = inv * (w1*b1*poly1 + w2*b2*poly2 + w3*b3*poly3)
 * where b1,b2,b3 are weighted smoothness indicators already in
 * xmm9,xmm10,xmm11 and s0..s4 are in xmm2..xmm6.
 * Result left in xmm15. Clobbers xmm7,xmm8,xmm12,xmm13,xmm14,xmm15.
 */
.macro WENO5 w1,w2,w3,p1a,p1b,p1c,p2a,p2b,p2c,p3a,p3b,p3c
    movsd \w1(%rip), %xmm7
    mulsd %xmm9, %xmm7
    movsd \w2(%rip), %xmm8
    mulsd %xmm10, %xmm8
    movsd \w3(%rip), %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm7, %xmm13
    addsd %xmm8, %xmm13
    addsd %xmm12, %xmm13
    movsd c1(%rip), %xmm14
    divsd %xmm13, %xmm14

    movsd \p1a(%rip), %xmm8
    mulsd %xmm2, %xmm8
    movsd \p1b(%rip), %xmm12
    mulsd %xmm3, %xmm12
    addsd %xmm12, %xmm8
    movsd \p1c(%rip), %xmm12
    mulsd %xmm4, %xmm12
    addsd %xmm12, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm8, %xmm15

    movsd \w2(%rip), %xmm7
    mulsd %xmm10, %xmm7
    movsd \p2a(%rip), %xmm8
    mulsd %xmm3, %xmm8
    movsd \p2b(%rip), %xmm12
    mulsd %xmm4, %xmm12
    addsd %xmm12, %xmm8
    movsd \p2c(%rip), %xmm12
    mulsd %xmm5, %xmm12
    addsd %xmm12, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm15

    movsd \w3(%rip), %xmm7
    mulsd %xmm11, %xmm7
    movsd \p3a(%rip), %xmm8
    mulsd %xmm4, %xmm8
    movsd \p3b(%rip), %xmm12
    mulsd %xmm5, %xmm12
    addsd %xmm12, %xmm8
    movsd \p3c(%rip), %xmm12
    mulsd %xmm6, %xmm12
    addsd %xmm12, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm15

    mulsd %xmm14, %xmm15
.endm

/*
 * Processes one variable (byte offset \off = 8*v within a 7-double cell)
 * for the current cell i.
 * %rsi -> Q(i-2,0) base, %rdx -> flat[i], %r8 -> qp[7*i], %rcx -> qm[7*i]
 */
.macro WENO_VAR off
    movsd \off(%rsi), %xmm2
    movsd 56+\off(%rsi), %xmm3
    movsd 112+\off(%rsi), %xmm4
    movsd 168+\off(%rsi), %xmm5
    movsd 224+\off(%rsi), %xmm6

    /* b1 */
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm13
    mulsd c2(%rip), %xmm13
    subsd %xmm13, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm2, %xmm8
    movsd %xmm3, %xmm13
    mulsd c4(%rip), %xmm13
    subsd %xmm13, %xmm8
    movsd %xmm4, %xmm13
    mulsd c3(%rip), %xmm13
    addsd %xmm13, %xmm8
    mulsd %xmm7, %xmm7
    mulsd %xmm8, %xmm8
    mulsd c13_12(%rip), %xmm7
    mulsd c025(%rip), %xmm8
    movsd %xmm7, %xmm9
    addsd %xmm8, %xmm9

    /* b2 */
    movsd %xmm3, %xmm7
    movsd %xmm4, %xmm13
    mulsd c2(%rip), %xmm13
    subsd %xmm13, %xmm7
    addsd %xmm5, %xmm7
    movsd %xmm3, %xmm8
    subsd %xmm5, %xmm8
    mulsd %xmm7, %xmm7
    mulsd %xmm8, %xmm8
    mulsd c13_12(%rip), %xmm7
    mulsd c025(%rip), %xmm8
    movsd %xmm7, %xmm10
    addsd %xmm8, %xmm10

    /* b3 */
    movsd %xmm4, %xmm7
    movsd %xmm5, %xmm13
    mulsd c2(%rip), %xmm13
    subsd %xmm13, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm4, %xmm8
    mulsd c3(%rip), %xmm8
    movsd %xmm5, %xmm13
    mulsd c4(%rip), %xmm13
    subsd %xmm13, %xmm8
    addsd %xmm6, %xmm8
    mulsd %xmm7, %xmm7
    mulsd %xmm8, %xmm8
    mulsd c13_12(%rip), %xmm7
    mulsd c025(%rip), %xmm8
    movsd %xmm7, %xmm11
    addsd %xmm8, %xmm11

    /* tau = |b1 - b3| */
    movsd %xmm9, %xmm12
    subsd %xmm11, %xmm12
    pxor %xmm13, %xmm13
    subsd %xmm12, %xmm13
    maxsd %xmm12, %xmm13
    movsd %xmm13, %xmm12

    /* weight b1,b2,b3 */
    addsd eps(%rip), %xmm9
    movsd %xmm12, %xmm13
    divsd %xmm9, %xmm13
    addsd c1(%rip), %xmm13
    movsd %xmm13, %xmm9

    addsd eps(%rip), %xmm10
    movsd %xmm12, %xmm13
    divsd %xmm10, %xmm13
    addsd c1(%rip), %xmm13
    movsd %xmm13, %xmm10

    addsd eps(%rip), %xmm11
    movsd %xmm12, %xmm13
    divsd %xmm11, %xmm13
    addsd c1(%rip), %xmm13
    movsd %xmm13, %xmm11

    /* up */
    WENO5 c01,c06,c03,c2_6,cm7_6,c11_6,cm1_6,c5_6,c2_6,c2_6,c5_6,cm1_6
    movsd (%rdx), %xmm13
    mulsd %xmm13, %xmm15
    movsd c1(%rip), %xmm7
    subsd %xmm13, %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm15
    movsd %xmm15, \off(%r8)

    /* um */
    WENO5 c03,c06,c01,cm1_6,c5_6,c2_6,c2_6,c5_6,cm1_6,c11_6,cm7_6,c2_6
    movsd (%rdx), %xmm13
    mulsd %xmm13, %xmm15
    movsd c1(%rip), %xmm7
    subsd %xmm13, %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm15
    movsd %xmm15, \off(%rcx)

    /* monotonicity check */
    movsd \off(%r8), %xmm13
    subsd %xmm4, %xmm13
    movsd %xmm4, %xmm7
    subsd \off(%rcx), %xmm7
    mulsd %xmm7, %xmm13
    pxor %xmm14, %xmm14
    ucomisd %xmm14, %xmm13
    jbe .Lreset\@
    jmp .Lskip\@
.Lreset\@:
    movsd %xmm4, \off(%r8)
    movsd %xmm4, \off(%rcx)
.Lskip\@:
.endm

.globl spark_weno
.type spark_weno, @function
spark_weno:
    /* rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp */
    xor %r9d, %r9d
.Lloop:
    cmp %rdi, %r9
    jge .Ldone

    WENO_VAR 0
    WENO_VAR 8
    WENO_VAR 16
    WENO_VAR 24
    WENO_VAR 32
    WENO_VAR 40
    WENO_VAR 48

    movsd (%r8), %xmm13
    maxsd %xmm0, %xmm13
    movsd %xmm13, (%r8)
    movsd 32(%r8), %xmm13
    maxsd %xmm1, %xmm13
    movsd %xmm13, 32(%r8)

    movsd (%rcx), %xmm13
    maxsd %xmm0, %xmm13
    movsd %xmm13, (%rcx)
    movsd 32(%rcx), %xmm13
    maxsd %xmm1, %xmm13
    movsd %xmm13, 32(%rcx)

    add $56, %rsi
    add $8, %rdx
    add $56, %rcx
    add $56, %r8
    inc %r9
    jmp .Lloop

.Ldone:
    ret
.size spark_weno, .-spark_weno
