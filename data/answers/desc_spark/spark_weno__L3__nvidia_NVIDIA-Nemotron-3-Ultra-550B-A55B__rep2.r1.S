.section .rodata
.align 16
const_13_12:    .double 1.0833333333333333
const_1_4:      .double 0.25
const_1_6:      .double 0.16666666666666666
const_0_1:      .double 0.1
const_0_6:      .double 0.6
const_0_3:      .double 0.3
const_1e_36:    .double 1e-36
const_1:        .double 1.0
const_2:        .double 2.0
const_3:        .double 3.0
const_4:        .double 4.0
const_5:        .double 5.0
const_6:        .double 6.0
const_7:        .double 7.0
const_11:       .double 11.0
const_neg1:     .double -1.0
const_abs_mask: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
const_zero:     .double 0.0

.section .text
.align 16
.globl spark_weno
.type spark_weno, @function
spark_weno:
    /* Prologue: allocate stack for s0-s4 (40 bytes) and flat (8 bytes) = 48 bytes */
    subq    $48, %rsp

    /* Save smalldens/smallpres in preserved XMM registers */
    movsd   %xmm0, %xmm7        /* smalldens -> xmm7 */
    movsd   %xmm1, %xmm8        /* smallpres -> xmm8 */

    /* Registers:
       rdi = n (counter)
       rsi = q (base pointer, advances by 56 each cell)
       rdx = flat (pointer, advances by 8 each cell)
       rcx = qm (output left, advances by 56 each cell)
       r8  = qp (output right, advances by 56 each cell)
       r9  = variable index v (0..6)
    */

    testq   %rdi, %rdi
    jz      .Lend

.Lcell_loop:
    /* Load flat[i] into xmm6 (preserved across variable loop) */
    movsd   (%rdx), %xmm6

    /* Loop over v = 0..6 */
    xorq    %r9, %r9
.Lvar_loop:
    /* Load s0..s4 from q into stack slots */
    movsd   (%rsi,%r9,8), %xmm0
    movsd   %xmm0, 0(%rsp)
    movsd   56(%rsi,%r9,8), %xmm0
    movsd   %xmm0, 8(%rsp)
    movsd   112(%rsi,%r9,8), %xmm0
    movsd   %xmm0, 16(%rsp)
    movsd   168(%rsi,%r9,8), %xmm0
    movsd   %xmm0, 24(%rsp)
    movsd   224(%rsi,%r9,8), %xmm0
    movsd   %xmm0, 32(%rsp)

    /* Keep s2 in xmm5 for later mixing/condition */
    movsd   16(%rsp), %xmm5

    /* ---------- Compute b1 ---------- */
    movsd   0(%rsp), %xmm0      /* s0 */
    movsd   8(%rsp), %xmm1      /* s1 */
    movsd   16(%rsp), %xmm2     /* s2 */

    /* tmp1 = s0 - 2*s1 + s2 */
    movsd   const_2(%rip), %xmm3
    mulsd   %xmm1, %xmm3        /* 2*s1 */
    movsd   %xmm0, %xmm4
    subsd   %xmm3, %xmm4        /* s0 - 2*s1 */
    addsd   %xmm2, %xmm4        /* tmp1 */

    /* tmp2 = s0 - 4*s1 + 3*s2 */
    movsd   const_4(%rip), %xmm3
    mulsd   %xmm1, %xmm3        /* 4*s1 */
    movsd   %xmm0, %xmm0
    subsd   %xmm3, %xmm0        /* s0 - 4*s1 */
    movsd   const_3(%rip), %xmm3
    mulsd   %xmm2, %xmm3        /* 3*s2 */
    addsd   %xmm3, %xmm0        /* tmp2 */

    /* b1 = 13/12*tmp1^2 + 1/4*tmp2^2 */
    mulsd   %xmm4, %xmm4        /* tmp1^2 */
    mulsd   %xmm0, %xmm0        /* tmp2^2 */
    movsd   const_13_12(%rip), %xmm3
    mulsd   %xmm4, %xmm3        /* 13/12 * tmp1^2 */
    movsd   const_1_4(%rip), %xmm4
    mulsd   %xmm0, %xmm4        /* 1/4 * tmp2^2 */
    addsd   %xmm4, %xmm3        /* b1 */
    movsd   %xmm3, %xmm9        /* save b1 in xmm9 */

    /* ---------- Compute b2 ---------- */
    movsd   8(%rsp), %xmm0      /* s1 */
    movsd   16(%rsp), %xmm1     /* s2 */
    movsd   24(%rsp), %xmm2     /* s3 */

    /* tmp1 = s1 - 2*s2 + s3 */
    movsd   const_2(%rip), %xmm3
    mulsd   %xmm1, %xmm3        /* 2*s2 */
    movsd   %xmm0, %xmm4
    subsd   %xmm3, %xmm4        /* s1 - 2*s2 */
    addsd   %xmm2, %xmm4        /* tmp1 */

    /* tmp2 = s1 - s3 */
    movsd   %xmm0, %xmm3
    subsd   %xmm2, %xmm3        /* tmp2 */

    /* b2 = 13/12*tmp1^2 + 1/4*tmp2^2 */
    mulsd   %xmm4, %xmm4
    mulsd   %xmm3, %xmm3
    movsd   const_13_12(%rip), %xmm0
    mulsd   %xmm4, %xmm0
    movsd   const_1_4(%rip), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm0        /* b2 */
    movsd   %xmm0, %xmm10       /* save b2 in xmm10 */

    /* ---------- Compute b3 ---------- */
    movsd   16(%rsp), %xmm0     /* s2 */
    movsd   24(%rsp), %xmm1     /* s3 */
    movsd   32(%rsp), %xmm2     /* s4 */

    /* tmp1 = s2 - 2*s3 + s4 */
    movsd   const_2(%rip), %xmm3
    mulsd   %xmm1, %xmm3        /* 2*s3 */
    movsd   %xmm0, %xmm4
    subsd   %xmm3, %xmm4        /* s2 - 2*s3 */
    addsd   %xmm2, %xmm4        /* tmp1 */

    /* tmp2 = 3*s2 - 4*s3 + s4 */
    movsd   const_3(%rip), %xmm3
    mulsd   %xmm0, %xmm3        /* 3*s2 */
    movsd   const_4(%rip), %xmm0
    mulsd   %xmm1, %xmm0        /* 4*s3 */
    subsd   %xmm0, %xmm3        /* 3*s2 - 4*s3 */
    addsd   %xmm2, %xmm3        /* tmp2 */

    /* b3 = 13/12*tmp1^2 + 1/4*tmp2^2 */
    mulsd   %xmm4, %xmm4
    mulsd   %xmm3, %xmm3
    movsd   const_13_12(%rip), %xmm0
    mulsd   %xmm4, %xmm0
    movsd   const_1_4(%rip), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm0        /* b3 */
    movsd   %xmm0, %xmm11       /* save b3 in xmm11 */

    /* ---------- tau = |b1 - b3| ---------- */
    movsd   %xmm9, %xmm0        /* b1 */
    subsd   %xmm11, %xmm0       /* b1 - b3 */
    andpd   const_abs_mask(%rip), %xmm0   /* absolute value */
    movsd   %xmm0, %xmm12       /* tau in xmm12 */

    /* ---------- c1 = 1 + tau/(b1 + 1e-36) ---------- */
    movsd   const_1e_36(%rip), %xmm0
    addsd   %xmm9, %xmm0        /* b1 + 1e-36 */
    movsd   %xmm12, %xmm1       /* tau */
    divsd   %xmm0, %xmm1
    movsd   const_1(%rip), %xmm0
    addsd   %xmm1, %xmm0        /* c1 in xmm0 */
    movsd   %xmm0, %xmm13       /* save c1 in xmm13 */

    /* ---------- c2 = 1 + tau/(b2 + 1e-36) ---------- */
    movsd   const_1e_36(%rip), %xmm0
    addsd   %xmm10, %xmm0       /* b2 + 1e-36 */
    movsd   %xmm12, %xmm1       /* tau */
    divsd   %xmm0, %xmm1
    movsd   const_1(%rip), %xmm0
    addsd   %xmm1, %xmm0        /* c2 in xmm0 */
    movsd   %xmm0, %xmm14       /* save c2 in xmm14 */

    /* ---------- c3 = 1 + tau/(b3 + 1e-36) ---------- */
    movsd   const_1e_36(%rip), %xmm0
    addsd   %xmm11, %xmm0       /* b3 + 1e-36 */
    movsd   %xmm12, %xmm1       /* tau */
    divsd   %xmm0, %xmm1
    movsd   const_1(%rip), %xmm0
    addsd   %xmm1, %xmm0        /* c3 in xmm0 */
    movsd   %xmm0, %xmm15       /* save c3 in xmm15 */

    /* Now we have c1 in xmm13, c2 in xmm14, c3 in xmm15.
       s2 in xmm5, flat in xmm6. Use xmm0-xmm4, xmm9-xmm12 for temporaries. */

    /* ---------- Right face candidates ---------- */
    /* r1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd   0(%rsp), %xmm0      /* s0 */
    movsd   8(%rsp), %xmm1      /* s1 */
    movsd   const_2(%rip), %xmm2
    mulsd   %xmm0, %xmm2        /* 2*s0 */
    movsd   const_7(%rip), %xmm3
    mulsd   %xmm1, %xmm3        /* 7*s1 */
    subsd   %xmm3, %xmm2        /* 2*s0 - 7*s1 */
    movsd   const_11(%rip), %xmm3
    mulsd   %xmm5, %xmm3        /* 11*s2 */
    addsd   %xmm3, %xmm2
    movsd   const_6(%rip), %xmm3
    divsd   %xmm3, %xmm2        /* r1 in xmm2 */
    movsd   %xmm2, %xmm9        /* save r1 in xmm9 */

    /* r2 = (-s1 + 5*s2 + 2*s3)/6 */
    movsd   8(%rsp), %xmm0      /* s1 */
    movsd   24(%rsp), %xmm1     /* s3 */
    movsd   const_neg1(%rip), %xmm2
    mulsd   %xmm0, %xmm2        /* -s1 */
    movsd   const_5(%rip), %xmm3
    mulsd   %xmm5, %xmm3        /* 5*s2 */
    addsd   %xmm3, %xmm2
    movsd   const_2(%rip), %xmm3
    mulsd   %xmm1, %xmm3        /* 2*s3 */
    addsd   %xmm3, %xmm2
    movsd   const_6(%rip), %xmm3
    divsd   %xmm3, %xmm2        /* r2 in xmm2 */
    movsd   %xmm2, %xmm10       /* save r2 in xmm10 */

    /* r3 = (2*s2 + 5*s3 - s4)/6 */
    movsd   24(%rsp), %xmm0     /* s3 */
    movsd   32(%rsp), %xmm1     /* s4 */
    movsd   const_2(%rip), %xmm2
    mulsd   %xmm5, %xmm2        /* 2*s2 */
    movsd   const_5(%rip), %xmm3
    mulsd   %xmm0, %xmm3        /* 5*s3 */
    addsd   %xmm3, %xmm2
    movsd   const_neg1(%rip), %xmm3
    mulsd   %xmm1, %xmm3        /* -s4 */
    addsd   %xmm3, %xmm2
    movsd   const_6(%rip), %xmm3
    divsd   %xmm3, %xmm2        /* r3 in xmm2 */
    movsd   %xmm2, %xmm11       /* save r3 in xmm11 */

    /* Right face weights: w1 = 0.1*c1, w2 = 0.6*c2, w3 = 0.3*c3 */
    movsd   const_0_1(%rip), %xmm0
    mulsd   %xmm13, %xmm0       /* w1 */
    movsd   const_0_6(%rip), %xmm1
    mulsd   %xmm14, %xmm1       /* w2 */
    movsd   const_0_3(%rip), %xmm2
    mulsd   %xmm15, %xmm2       /* w3 */

    /* Sum weights */
    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3        /* sum_w in xmm3 */

    /* Weighted sum: (w1*r1 + w2*r2 + w3*r3) / sum_w */
    mulsd   %xmm9, %xmm0        /* w1*r1 */
    mulsd   %xmm10, %xmm1       /* w2*r2 */
    mulsd   %xmm11, %xmm2       /* w3*r3 */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    divsd   %xmm3, %xmm0        /* right_face in xmm0 */
    movsd   %xmm0, %xmm9        /* save right_face in xmm9 */

    /* ---------- Left face candidates ---------- */
    /* l1 = (-s0 + 5*s1 + 2*s2)/6 */
    movsd   0(%rsp), %xmm0      /* s0 */
    movsd   8(%rsp), %xmm1      /* s1 */
    movsd   const_neg1(%rip), %xmm2
    mulsd   %xmm0, %xmm2        /* -s0 */
    movsd   const_5(%rip), %xmm3
    mulsd   %xmm1, %xmm3        /* 5*s1 */
    addsd   %xmm3, %xmm2
    movsd   const_2(%rip), %xmm3
    mulsd   %xmm5, %xmm3        /* 2*s2 */
    addsd   %xmm3, %xmm2
    movsd   const_6(%rip), %xmm3
    divsd   %xmm3, %xmm2        /* l1 in xmm2 */
    movsd   %xmm2, %xmm10       /* save l1 in xmm10 */

    /* l2 = (2*s1 + 5*s2 - s3)/6 */
    movsd   8(%rsp), %xmm0      /* s1 */
    movsd   24(%rsp), %xmm1     /* s3 */
    movsd   const_2(%rip), %xmm2
    mulsd   %xmm0, %xmm2        /* 2*s1 */
    movsd   const_5(%rip), %xmm3
    mulsd   %xmm5, %xmm3        /* 5*s2 */
    addsd   %xmm3, %xmm2
    movsd   const_neg1(%rip), %xmm3
    mulsd   %xmm1, %xmm3        /* -s3 */
    addsd   %xmm3, %xmm2
    movsd   const_6(%rip), %xmm3
    divsd   %xmm3, %xmm2        /* l2 in xmm2 */
    movsd   %xmm2, %xmm11       /* save l2 in xmm11 */

    /* l3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd   24(%rsp), %xmm0     /* s3 */
    movsd   32(%rsp), %xmm1     /* s4 */
    movsd   const_11(%rip), %xmm2
    mulsd   %xmm5, %xmm2        /* 11*s2 */
    movsd   const_7(%rip), %xmm3
    mulsd   %xmm0, %xmm3        /* 7*s3 */
    subsd   %xmm3, %xmm2
    movsd   const_2(%rip), %xmm3
    mulsd   %xmm1, %xmm3        /* 2*s4 */
    addsd   %xmm3, %xmm2
    movsd   const_6(%rip), %xmm3
    divsd   %xmm3, %xmm2        /* l3 in xmm2 */
    movsd   %xmm2, %xmm12       /* save l3 in xmm12 */

    /* Left face weights: w1 = 0.3*c1, w2 = 0.6*c2, w3 = 0.1*c3 */
    movsd   const_0_3(%rip), %xmm0
    mulsd   %xmm13, %xmm0       /* w1 */
    movsd   const_0_6(%rip), %xmm1
    mulsd   %xmm14, %xmm1       /* w2 */
    movsd   const_0_1(%rip), %xmm2
    mulsd   %xmm15, %xmm2       /* w3 */

    /* Sum weights */
    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3        /* sum_w in xmm3 */

    /* Weighted sum */
    mulsd   %xmm10, %xmm0       /* w1*l1 */
    mulsd   %xmm11, %xmm1       /* w2*l2 */
    mulsd   %xmm12, %xmm2       /* w3*l3 */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    divsd   %xmm3, %xmm0        /* left_face in xmm0 */
    movsd   %xmm0, %xmm10       /* save left_face in xmm10 */

    /* ---------- Mix with flat ---------- */
    /* right_face = flat * right_face + (1-flat) * s2 */
    movsd   %xmm6, %xmm0        /* flat */
    movsd   %xmm9, %xmm1        /* right_face */
    mulsd   %xmm1, %xmm0        /* flat * right_face */
    movsd   const_1(%rip), %xmm1
    subsd   %xmm6, %xmm1        /* 1-flat */
    mulsd   %xmm5, %xmm1        /* (1-flat)*s2 */
    addsd   %xmm1, %xmm0        /* mixed right in xmm0 */
    movsd   %xmm0, %xmm9        /* save mixed right */

    /* left_face = flat * left_face + (1-flat) * s2 */
    movsd   %xmm6, %xmm0        /* flat */
    movsd   %xmm10, %xmm1       /* left_face */
    mulsd   %xmm1, %xmm0        /* flat * left_face */
    movsd   const_1(%rip), %xmm1
    subsd   %xmm6, %xmm1        /* 1-flat */
    mulsd   %xmm5, %xmm1        /* (1-flat)*s2 */
    addsd   %xmm1, %xmm0        /* mixed left in xmm0 */
    movsd   %xmm0, %xmm10       /* save mixed left */

    /* ---------- Check condition (right - s2)*(s2 - left) <= 0 ---------- */
    movsd   %xmm9, %xmm0        /* right_face */
    subsd   %xmm5, %xmm0        /* right - s2 */
    movsd   %xmm5, %xmm1        /* s2 */
    subsd   %xmm10, %xmm1       /* s2 - left */
    mulsd   %xmm1, %xmm0        /* product */
    ucomisd const_zero(%rip), %xmm0
    jbe     .Lset_to_s2         /* if product <= 0, set both to s2 */

    /* Store mixed faces */
    movsd   %xmm10, (%rcx,%r9,8)        /* qm[7*i+v] */
    movsd   %xmm9,  (%r8,%r9,8)         /* qp[7*i+v] */
    jmp     .Lnext_var

.Lset_to_s2:
    movsd   %xmm5, (%rcx,%r9,8)         /* qm = s2 */
    movsd   %xmm5, (%r8,%r9,8)          /* qp = s2 */

.Lnext_var:
    incq    %r9
    cmpq    $7, %r9
    jne     .Lvar_loop

    /* ---------- After all 7 variables, enforce minimum density and pressure ---------- */
    /* Density is variable 0, pressure is variable 4 */
    /* smalldens in xmm7, smallpres in xmm8 */

    /* Density at qm[7*i+0] and qp[7*i+0] */
    movsd   (%rcx), %xmm0       /* qm density */
    maxsd   %xmm7, %xmm0
    movsd   %xmm0, (%rcx)
    movsd   (%r8), %xmm0        /* qp density */
    maxsd   %xmm7, %xmm0
    movsd   %xmm0, (%r8)

    /* Pressure at qm[7*i+4] and qp[7*i+4] (offset 4*8=32) */
    movsd   32(%rcx), %xmm0     /* qm pressure */
    maxsd   %xmm8, %xmm0
    movsd   %xmm0, 32(%rcx)
    movsd   32(%r8), %xmm0      /* qp pressure */
    maxsd   %xmm8, %xmm0
    movsd   %xmm0, 32(%r8)

    /* Advance pointers for next cell */
    addq    $56, %rsi           /* q += 56 (7*8) */
    addq    $8,  %rdx           /* flat += 8 */
    addq    $56, %rcx           /* qm += 56 */
    addq    $56, %r8            /* qp += 56 */

    decq    %rdi
    jnz     .Lcell_loop

.Lend:
    addq    $48, %rsp
    ret

.size spark_weno, .-spark_weno
