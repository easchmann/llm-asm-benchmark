/* call-id: 955548 */
    .section .rodata
    .align 8
C1312:  .double 1.0833333333333333
C14:    .double 0.25
EPS:    .double 1e-36
ONE:    .double 1.0
D1R:    .double 0.1
D2:     .double 0.6
D3R:    .double 0.3
D1L:    .double 0.3
D3L:    .double 0.1
C2:     .double 2.0
C3:     .double 3.0
C4:     .double 4.0
C5:     .double 5.0
C7:     .double 7.0
C11:    .double 11.0
CNEG1:  .double -1.0
SIXTH:  .double 0.16666666666666666
    .align 16
ABSMASK:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl spark_weno
    .type spark_weno,@function
spark_weno:
    /* rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp */
    movapd %xmm0, %xmm14
    movapd %xmm1, %xmm15

    leaq   112(%rsi), %r9      /* r9 -> q cell base (variable 0 of cell i) */
    xorq   %rax, %rax          /* i = 0 */

.Louter:
    cmpq   %rdi, %rax
    jge    .Ldone

    movsd  (%rdx), %xmm13
    addq   $8, %rdx

    xorq   %r10, %r10          /* v = 0 */

.Linner:
    movsd  -112(%r9,%r10,8), %xmm0   /* s0 */
    movsd  -56(%r9,%r10,8), %xmm1    /* s1 */
    movsd  (%r9,%r10,8), %xmm2       /* s2 */
    movsd  56(%r9,%r10,8), %xmm3     /* s3 */
    movsd  112(%r9,%r10,8), %xmm4    /* s4 */

    /* ---- b1 -> xmm7 ---- */
    movapd %xmm0, %xmm9
    movapd %xmm1, %xmm10
    addsd  %xmm10, %xmm10
    subsd  %xmm10, %xmm9
    addsd  %xmm2, %xmm9              /* t1 */
    movapd %xmm9, %xmm10
    mulsd  %xmm9, %xmm10              /* t1^2 */
    mulsd  C1312(%rip), %xmm10

    movapd %xmm0, %xmm11
    movapd %xmm1, %xmm9
    mulsd  C4(%rip), %xmm9
    subsd  %xmm9, %xmm11
    movapd %xmm2, %xmm9
    mulsd  C3(%rip), %xmm9
    addsd  %xmm9, %xmm11              /* t2 */
    mulsd  %xmm11, %xmm11             /* t2^2 */
    mulsd  C14(%rip), %xmm11

    addsd  %xmm11, %xmm10
    movapd %xmm10, %xmm7              /* b1 */

    /* ---- b2 -> xmm6 ---- */
    movapd %xmm1, %xmm9
    movapd %xmm2, %xmm10
    addsd  %xmm10, %xmm10
    subsd  %xmm10, %xmm9
    addsd  %xmm3, %xmm9               /* t3 */
    mulsd  %xmm9, %xmm9               /* t3^2 */
    mulsd  C1312(%rip), %xmm9

    movapd %xmm1, %xmm10
    subsd  %xmm3, %xmm10              /* t4 */
    mulsd  %xmm10, %xmm10             /* t4^2 */
    mulsd  C14(%rip), %xmm10

    addsd  %xmm10, %xmm9
    movapd %xmm9, %xmm6                /* b2 */

    /* ---- b3 -> xmm8 ---- */
    movapd %xmm2, %xmm9
    movapd %xmm3, %xmm10
    addsd  %xmm10, %xmm10
    subsd  %xmm10, %xmm9
    addsd  %xmm4, %xmm9               /* t5 */
    mulsd  %xmm9, %xmm9               /* t5^2 */
    mulsd  C1312(%rip), %xmm9

    movapd %xmm2, %xmm10
    mulsd  C3(%rip), %xmm10
    movapd %xmm3, %xmm11
    mulsd  C4(%rip), %xmm11
    subsd  %xmm11, %xmm10
    addsd  %xmm4, %xmm10              /* t6 */
    mulsd  %xmm10, %xmm10             /* t6^2 */
    mulsd  C14(%rip), %xmm10

    addsd  %xmm10, %xmm9
    movapd %xmm9, %xmm8                /* b3 */

    /* tau = |b1-b3| */
    movapd %xmm7, %xmm9
    subsd  %xmm8, %xmm9
    andpd  ABSMASK(%rip), %xmm9

    /* c1 */
    movapd %xmm7, %xmm10
    addsd  EPS(%rip), %xmm10
    movapd %xmm9, %xmm11
    divsd  %xmm10, %xmm11
    addsd  ONE(%rip), %xmm11
    movapd %xmm11, %xmm7

    /* c2 */
    movapd %xmm6, %xmm10
    addsd  EPS(%rip), %xmm10
    movapd %xmm9, %xmm11
    divsd  %xmm10, %xmm11
    addsd  ONE(%rip), %xmm11
    movapd %xmm11, %xmm6

    /* c3 */
    movapd %xmm8, %xmm10
    addsd  EPS(%rip), %xmm10
    movapd %xmm9, %xmm11
    divsd  %xmm10, %xmm11
    addsd  ONE(%rip), %xmm11
    movapd %xmm11, %xmm8

    /* right weights -> w1r=xmm5, w2r=xmm9, w3r=xmm10 */
    movapd %xmm7, %xmm5
    mulsd  D1R(%rip), %xmm5
    movapd %xmm6, %xmm9
    mulsd  D2(%rip), %xmm9
    movapd %xmm8, %xmm10
    mulsd  D3R(%rip), %xmm10
    movapd %xmm5, %xmm11
    addsd  %xmm9, %xmm11
    addsd  %xmm10, %xmm11
    divsd  %xmm11, %xmm5
    divsd  %xmm11, %xmm9
    divsd  %xmm11, %xmm10

    /* r_raw -> xmm5 */
    movapd %xmm0, %xmm11
    mulsd  C2(%rip), %xmm11
    movapd %xmm1, %xmm12
    mulsd  C7(%rip), %xmm12
    subsd  %xmm12, %xmm11
    movapd %xmm2, %xmm12
    mulsd  C11(%rip), %xmm12
    addsd  %xmm12, %xmm11
    mulsd  SIXTH(%rip), %xmm11
    mulsd  %xmm5, %xmm11
    movapd %xmm11, %xmm5

    movapd %xmm1, %xmm11
    mulsd  CNEG1(%rip), %xmm11
    movapd %xmm2, %xmm12
    mulsd  C5(%rip), %xmm12
    addsd  %xmm12, %xmm11
    movapd %xmm3, %xmm12
    mulsd  C2(%rip), %xmm12
    addsd  %xmm12, %xmm11
    mulsd  SIXTH(%rip), %xmm11
    mulsd  %xmm9, %xmm11
    addsd  %xmm11, %xmm5

    movapd %xmm2, %xmm11
    mulsd  C2(%rip), %xmm11
    movapd %xmm3, %xmm12
    mulsd  C5(%rip), %xmm12
    addsd  %xmm12, %xmm11
    subsd  %xmm4, %xmm11
    mulsd  SIXTH(%rip), %xmm11
    mulsd  %xmm10, %xmm11
    addsd  %xmm11, %xmm5             /* xmm5 = r_raw */

    /* left weights -> w1l=xmm7, w2l=xmm6, w3l=xmm8 */
    mulsd  D1L(%rip), %xmm7
    mulsd  D2(%rip), %xmm6
    mulsd  D3L(%rip), %xmm8
    movapd %xmm7, %xmm9
    addsd  %xmm6, %xmm9
    addsd  %xmm8, %xmm9
    divsd  %xmm9, %xmm7
    divsd  %xmm9, %xmm6
    divsd  %xmm9, %xmm8

    /* l_raw -> xmm7 */
    movapd %xmm0, %xmm11
    mulsd  CNEG1(%rip), %xmm11
    movapd %xmm1, %xmm12
    mulsd  C5(%rip), %xmm12
    addsd  %xmm12, %xmm11
    movapd %xmm2, %xmm12
    mulsd  C2(%rip), %xmm12
    addsd  %xmm12, %xmm11
    mulsd  SIXTH(%rip), %xmm11
    mulsd  %xmm7, %xmm11
    movapd %xmm11, %xmm7

    movapd %xmm1, %xmm11
    mulsd  C2(%rip), %xmm11
    movapd %xmm2, %xmm12
    mulsd  C5(%rip), %xmm12
    addsd  %xmm12, %xmm11
    subsd  %xmm3, %xmm11
    mulsd  SIXTH(%rip), %xmm11
    mulsd  %xmm6, %xmm11
    addsd  %xmm11, %xmm7

    movapd %xmm2, %xmm11
    mulsd  C11(%rip), %xmm11
    movapd %xmm3, %xmm12
    mulsd  C7(%rip), %xmm12
    subsd  %xmm12, %xmm11
    movapd %xmm4, %xmm12
    mulsd  C2(%rip), %xmm12
    addsd  %xmm12, %xmm11
    mulsd  SIXTH(%rip), %xmm11
    mulsd  %xmm8, %xmm11
    addsd  %xmm11, %xmm7             /* xmm7 = l_raw */

    /* blend with flat factor */
    movapd %xmm5, %xmm0
    subsd  %xmm2, %xmm0
    mulsd  %xmm13, %xmm0
    addsd  %xmm2, %xmm0              /* r_final */

    movapd %xmm7, %xmm1
    subsd  %xmm2, %xmm1
    mulsd  %xmm13, %xmm1
    addsd  %xmm2, %xmm1              /* l_final */

    /* clamp check */
    movapd %xmm0, %xmm3
    subsd  %xmm2, %xmm3               /* r_final - s2 */
    movapd %xmm2, %xmm4
    subsd  %xmm1, %xmm4               /* s2 - l_final */
    mulsd  %xmm4, %xmm3               /* product */
    xorpd  %xmm6, %xmm6
    ucomisd %xmm6, %xmm3
    ja     .Lskip_v
    movapd %xmm2, %xmm0
    movapd %xmm2, %xmm1
.Lskip_v:
    movsd  %xmm0, (%r8,%r10,8)
    movsd  %xmm1, (%rcx,%r10,8)

    incq   %r10
    cmpq   $7, %r10
    jl     .Linner

    /* clamp density/pressure for this cell */
    movsd  (%rcx), %xmm0
    maxsd  %xmm14, %xmm0
    movsd  %xmm0, (%rcx)
    movsd  (%r8), %xmm0
    maxsd  %xmm14, %xmm0
    movsd  %xmm0, (%r8)
    movsd  32(%rcx), %xmm0
    maxsd  %xmm15, %xmm0
    movsd  %xmm0, 32(%rcx)
    movsd  32(%r8), %xmm0
    maxsd  %xmm15, %xmm0
    movsd  %xmm0, 32(%r8)

    addq   $56, %rcx
    addq   $56, %r8
    addq   $56, %r9
    incq   %rax
    jmp    .Louter

.Ldone:
    ret
    .size spark_weno, .-spark_weno
