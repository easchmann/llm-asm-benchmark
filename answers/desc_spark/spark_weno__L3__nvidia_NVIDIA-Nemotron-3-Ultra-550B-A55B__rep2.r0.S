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
const_abs_mask: .quad 0x7FFFFFFFFFFFFFFF
const_zero:     .double 0.0

.section .text
.align 16
.globl spark_weno
.type spark_weno, @function
spark_weno:
    /* Prologue: allocate stack frame for temporaries (80 bytes, 16-byte aligned)
       Layout:
         rsp+0   .. rsp+39 : s0..s4 (5 doubles)
         rsp+40            : flat[i] (1 double)
         rsp+48            : smalldens (1 double)
         rsp+56            : smallpres (1 double)
         rsp+64 .. rsp+79 : unused padding for alignment
    */
    subq    $80, %rsp

    /* Save smalldens and smallpres from xmm0, xmm1 */
    movsd   %xmm0, 48(%rsp)
    movsd   %xmm1, 56(%rsp)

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
    /* Load flat[i] and store to stack */
    movsd   (%rdx), %xmm0
    movsd   %xmm0, 40(%rsp)

    /* Loop over v = 0..6 */
    xorq    %r9, %r9
.Lvar_loop:
    /* Load s0..s4 from q into stack slots */
    /* s0 = q[7*i + v] = [rsi + 8*r9] */
    movsd   (%rsi,%r9,8), %xmm0
    movsd   %xmm0, 0(%rsp)
    /* s1 = q[7*i + 7 + v] = [rsi + 56 + 8*r9] */
    movsd   56(%rsi,%r9,8), %xmm0
    movsd   %xmm0, 8(%rsp)
    /* s2 = q[7*i + 14 + v] = [rsi + 112 + 8*r9] */
    movsd   112(%rsi,%r9,8), %xmm0
    movsd   %xmm0, 16(%rsp)
    /* s3 = q[7*i + 21 + v] = [rsi + 168 + 8*r9] */
    movsd   168(%rsi,%r9,8), %xmm0
    movsd   %xmm0, 24(%rsp)
    /* s4 = q[7*i + 28 + v] = [rsi + 224 + 8*r9] */
    movsd   224(%rsi,%r9,8), %xmm0
    movsd   %xmm0, 32(%rsp)

    /* ---------- Compute b1 ---------- */
    /* Load s0, s1, s2 */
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
    movsd   %xmm0, %xmm5
    subsd   %xmm3, %xmm5        /* s0 - 4*s1 */
    movsd   const_3(%rip), %xmm3
    mulsd   %xmm2, %xmm3        /* 3*s2 */
    addsd   %xmm3, %xmm5        /* tmp2 */

    /* b1 = 13/12*tmp1^2 + 1/4*tmp2^2 */
    mulsd   %xmm4, %xmm4        /* tmp1^2 */
    mulsd   %xmm5, %xmm5        /* tmp2^2 */
    movsd   const_13_12(%rip), %xmm3
    mulsd   %xmm4, %xmm3        /* 13/12 * tmp1^2 */
    movsd   const_1_4(%rip), %xmm4
    mulsd   %xmm5, %xmm4        /* 1/4 * tmp2^2 */
    addsd   %xmm4, %xmm3        /* b1 */
    movsd   %xmm3, %xmm5        /* save b1 in xmm5 */

    /* ---------- Compute b2 ---------- */
    /* Load s1, s2, s3 */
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
    movsd   %xmm0, %xmm6        /* save b2 in xmm6 */

    /* ---------- Compute b3 ---------- */
    /* Load s2, s3, s4 */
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
    movsd   const_4(%rip), %xmm5
    mulsd   %xmm1, %xmm5        /* 4*s3 */
    movsd   %xmm3, %xmm7
    subsd   %xmm5, %xmm7        /* 3*s2 - 4*s3 */
    addsd   %xmm2, %xmm7        /* tmp2 */

    /* b3 = 13/12*tmp1^2 + 1/4*tmp2^2 */
    mulsd   %xmm4, %xmm4
    mulsd   %xmm7, %xmm7
    movsd   const_13_12(%rip), %xmm3
    mulsd   %xmm4, %xmm3
    movsd   const_1_4(%rip), %xmm4
    mulsd   %xmm7, %xmm4
    addsd   %xmm4, %xmm3        /* b3 */
    movsd   %xmm3, %xmm7        /* save b3 in xmm7 */

    /* ---------- tau = |b1 - b3| ---------- */
    movsd   %xmm5, %xmm0
    subsd   %xmm7, %xmm0        /* b1 - b3 */
    andpd   const_abs_mask(%rip), %xmm0   /* absolute value */
    /* tau now in xmm0 */

    /* ---------- c1 = 1 + tau/(b1 + 1e-36) ---------- */
    movsd   const_1e_36(%rip), %xmm1
    addsd   %xmm5, %xmm1        /* b1 + 1e-36 */
    movsd   %xmm0, %xmm2        /* tau */
    divsd   %xmm1, %xmm2
    movsd   const_1(%rip), %xmm1
    addsd   %xmm2, %xmm1        /* c1 in xmm1 */

    /* ---------- c2 = 1 + tau/(b2 + 1e-36) ---------- */
    movsd   %xmm0, %xmm2        /* tau */
    movsd   const_1e_36(%rip), %xmm3
    addsd   %xmm6, %xmm3        /* b2 + 1e-36 */
    divsd   %xmm3, %xmm2
    movsd   const_1(%rip), %xmm3
    addsd   %xmm2, %xmm3        /* c2 in xmm3 */

    /* ---------- c3 = 1 + tau/(b3 + 1e-36) ---------- */
    movsd   %xmm0, %xmm2        /* tau */
    movsd   const_1e_36(%rip), %xmm4
    addsd   %xmm7, %xmm4        /* b3 + 1e-36 */
    divsd   %xmm4, %xmm2
    movsd   const_1(%rip), %xmm4
    addsd   %xmm2, %xmm4        /* c3 in xmm4 */

    /* Now we have c1 in xmm1, c2 in xmm3, c3 in xmm4.
       We'll keep them there. Use xmm0, xmm2, xmm5, xmm6, xmm7 for temporaries. */

    /* ---------- Right face candidates ---------- */
    /* r1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd   0(%rsp), %xmm0      /* s0 */
    movsd   8(%rsp), %xmm2      /* s1 */
    movsd   16(%rsp), %xmm5     /* s2 */
    movsd   const_2(%rip), %xmm6
    mulsd   %xmm0, %xmm6        /* 2*s0 */
    movsd   const_7(%rip), %xmm7
    mulsd   %xmm2, %xmm7        /* 7*s1 */
    subsd   %xmm7, %xmm6        /* 2*s0 - 7*s1 */
    movsd   const_11(%rip), %xmm7
    mulsd   %xmm5, %xmm7        /* 11*s2 */
    addsd   %xmm7, %xmm6        /* 2*s0 - 7*s1 + 11*s2 */
    movsd   const_6(%rip), %xmm7
    divsd   %xmm7, %xmm6        /* r1 in xmm6 */

    /* r2 = (-s1 + 5*s2 + 2*s3)/6 */
    movsd   8(%rsp), %xmm0      /* s1 */
    movsd   16(%rsp), %xmm2     /* s2 */
    movsd   24(%rsp), %xmm5     /* s3 */
    movsd   const_neg1(%rip), %xmm7
    mulsd   %xmm0, %xmm7        /* -s1 */
    movsd   const_5(%rip), %xmm0
    mulsd   %xmm2, %xmm0        /* 5*s2 */
    addsd   %xmm0, %xmm7
    movsd   const_2(%rip), %xmm0
    mulsd   %xmm5, %xmm0        /* 2*s3 */
    addsd   %xmm0, %xmm7
    movsd   const_6(%rip), %xmm0
    divsd   %xmm0, %xmm7        /* r2 in xmm7 */

    /* r3 = (2*s2 + 5*s3 - s4)/6 */
    movsd   16(%rsp), %xmm0     /* s2 */
    movsd   24(%rsp), %xmm2     /* s3 */
    movsd   32(%rsp), %xmm5     /* s4 */
    movsd   const_2(%rip), %xmm6
    mulsd   %xmm0, %xmm6        /* 2*s2 */
    movsd   const_5(%rip), %xmm0
    mulsd   %xmm2, %xmm0        /* 5*s3 */
    addsd   %xmm0, %xmm6
    movsd   const_neg1(%rip), %xmm0
    mulsd   %xmm5, %xmm0        /* -s4 */
    addsd   %xmm0, %xmm6
    movsd   const_6(%rip), %xmm0
    divsd   %xmm0, %xmm6        /* r3 in xmm6 */

    /* Now r1 in xmm6? Wait, r1 was in xmm6, but we overwrote xmm6 with r3.
       We need to keep all three. Let's reassign:
       r1 -> xmm5, r2 -> xmm6, r3 -> xmm7.
       We'll recompute with that in mind. But to avoid huge code, we'll just recompute correctly.
       Actually, we can store r1 to stack temporarily. Let's use stack slot 48 (unused) for r1. */
    movsd   %xmm6, 48(%rsp)     /* store r1 (but xmm6 now holds r3) - we need to save r1 before computing r3.
       This is getting messy. Let's restructure: compute r1, store to stack; compute r2, store to stack; compute r3, keep in register.
       We'll use stack slots 48, 56 for r1, r2. */

    /* Recompute right candidates with stack storage */
    /* r1 */
    movsd   0(%rsp), %xmm0
    movsd   8(%rsp), %xmm2
    movsd   16(%rsp), %xmm5
    movsd   const_2(%rip), %xmm6
    mulsd   %xmm0, %xmm6
    movsd   const_7(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    subsd   %xmm7, %xmm6
    movsd   const_11(%rip), %xmm7
    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm6
    movsd   const_6(%rip), %xmm7
    divsd   %xmm7, %xmm6
    movsd   %xmm6, 48(%rsp)     /* r1 */

    /* r2 */
    movsd   8(%rsp), %xmm0
    movsd   16(%rsp), %xmm2
    movsd   24(%rsp), %xmm5
    movsd   const_neg1(%rip), %xmm6
    mulsd   %xmm0, %xmm6
    movsd   const_5(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movsd   const_2(%rip), %xmm7
    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm6
    movsd   const_6(%rip), %xmm7
    divsd   %xmm7, %xmm6
    movsd   %xmm6, 56(%rsp)     /* r2 */

    /* r3 */
    movsd   16(%rsp), %xmm0
    movsd   24(%rsp), %xmm2
    movsd   32(%rsp), %xmm5
    movsd   const_2(%rip), %xmm6
    mulsd   %xmm0, %xmm6
    movsd   const_5(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movsd   const_neg1(%rip), %xmm7
    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm6
    movsd   const_6(%rip), %xmm7
    divsd   %xmm7, %xmm6        /* r3 in xmm6 */

    /* Load r1, r2 */
    movsd   48(%rsp), %xmm5     /* r1 */
    movsd   56(%rsp), %xmm7     /* r2 */
    /* Now r1 in xmm5, r2 in xmm7, r3 in xmm6 */

    /* Right face weights: w1 = 0.1*c1, w2 = 0.6*c2, w3 = 0.3*c3 */
    movsd   const_0_1(%rip), %xmm0
    mulsd   %xmm1, %xmm0        /* w1 */
    movsd   const_0_6(%rip), %xmm2
    mulsd   %xmm3, %xmm2        /* w2 */
    movsd   const_0_3(%rip), %xmm3
    mulsd   %xmm4, %xmm3        /* w3 */

    /* Sum weights */
    movsd   %xmm0, %xmm4
    addsd   %xmm2, %xmm4
    addsd   %xmm3, %xmm4        /* sum_w in xmm4 */

    /* Weighted sum: (w1*r1 + w2*r2 + w3*r3) / sum_w */
    mulsd   %xmm5, %xmm0        /* w1*r1 */
    mulsd   %xmm7, %xmm2        /* w2*r2 */
    mulsd   %xmm6, %xmm3        /* w3*r3 */
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    divsd   %xmm4, %xmm0        /* right_face in xmm0 */

    /* ---------- Left face candidates ---------- */
    /* l1 = (-s0 + 5*s1 + 2*s2)/6 */
    movsd   0(%rsp), %xmm2      /* s0 */
    movsd   8(%rsp), %xmm3      /* s1 */
    movsd   16(%rsp), %xmm4     /* s2 */
    movsd   const_neg1(%rip), %xmm5
    mulsd   %xmm2, %xmm5        /* -s0 */
    movsd   const_5(%rip), %xmm6
    mulsd   %xmm3, %xmm6        /* 5*s1 */
    addsd   %xmm6, %xmm5
    movsd   const_2(%rip), %xmm6
    mulsd   %xmm4, %xmm6        /* 2*s2 */
    addsd   %xmm6, %xmm5
    movsd   const_6(%rip), %xmm6
    divsd   %xmm6, %xmm5        /* l1 in xmm5 */

    /* l2 = (2*s1 + 5*s2 - s3)/6 */
    movsd   8(%rsp), %xmm2      /* s1 */
    movsd   16(%rsp), %xmm3     /* s2 */
    movsd   24(%rsp), %xmm4     /* s3 */
    movsd   const_2(%rip), %xmm6
    mulsd   %xmm2, %xmm6        /* 2*s1 */
    movsd   const_5(%rip), %xmm7
    mulsd   %xmm3, %xmm7        /* 5*s2 */
    addsd   %xmm7, %xmm6
    movsd   const_neg1(%rip), %xmm7
    mulsd   %xmm4, %xmm7        /* -s3 */
    addsd   %xmm7, %xmm6
    movsd   const_6(%rip), %xmm7
    divsd   %xmm7, %xmm6        /* l2 in xmm6 */

    /* l3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd   16(%rsp), %xmm2     /* s2 */
    movsd   24(%rsp), %xmm3     /* s3 */
    movsd   32(%rsp), %xmm4     /* s4 */
    movsd   const_11(%rip), %xmm7
    mulsd   %xmm2, %xmm7        /* 11*s2 */
    movsd   const_7(%rip), %xmm2
    mulsd   %xmm3, %xmm2        /* 7*s3 */
    subsd   %xmm2, %xmm7
    movsd   const_2(%rip), %xmm2
    mulsd   %xmm4, %xmm2        /* 2*s4 */
    addsd   %xmm2, %xmm7
    movsd   const_6(%rip), %xmm2
    divsd   %xmm2, %xmm7        /* l3 in xmm7 */

    /* Left face weights: w1 = 0.3*c1, w2 = 0.6*c2, w3 = 0.1*c3 */
    movsd   const_0_3(%rip), %xmm2
    mulsd   %xmm1, %xmm2        /* w1 */
    movsd   const_0_6(%rip), %xmm3
    mulsd   %xmm3, %xmm3        /* w2 (c2 in xmm3) */
    movsd   const_0_1(%rip), %xmm4
    mulsd   %xmm4, %xmm4        /* w3 (c3 in xmm4) */

    /* Sum weights */
    movsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1        /* sum_w in xmm1 */

    /* Weighted sum */
    mulsd   %xmm5, %xmm2        /* w1*l1 */
    mulsd   %xmm6, %xmm3        /* w2*l2 */
    mulsd   %xmm7, %xmm4        /* w3*l3 */
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    divsd   %xmm1, %xmm2        /* left_face in xmm2 */

    /* ---------- Mix with flat ---------- */
    /* right_face = flat * right_face + (1-flat) * s2 */
    movsd   40(%rsp), %xmm1     /* flat */
    movsd   16(%rsp), %xmm3     /* s2 */
    movsd   %xmm1, %xmm4
    mulsd   %xmm0, %xmm4        /* flat * right_face */
    movsd   const_1(%rip), %xmm5
    subsd   %xmm1, %xmm5        /* 1-flat */
    mulsd   %xmm3, %xmm5        /* (1-flat)*s2 */
    addsd   %xmm5, %xmm4        /* mixed right in xmm4 */

    /* left_face = flat * left_face + (1-flat) * s2 */
    movsd   %xmm1, %xmm5
    mulsd   %xmm2, %xmm5        /* flat * left_face */
    movsd   const_1(%rip), %xmm6
    subsd   %xmm1, %xmm6        /* 1-flat */
    mulsd   %xmm3, %xmm6        /* (1-flat)*s2 */
    addsd   %xmm6, %xmm5        /* mixed left in xmm5 */

    /* ---------- Check condition (right - s2)*(s2 - left) <= 0 ---------- */
    movsd   %xmm4, %xmm0        /* right_face */
    subsd   %xmm3, %xmm0        /* right - s2 */
    movsd   %xmm3, %xmm1        /* s2 */
    subsd   %xmm5, %xmm1        /* s2 - left */
    mulsd   %xmm1, %xmm0        /* product */
    ucomisd const_zero(%rip), %xmm0
    jbe     .Lset_to_s2         /* if product <= 0, set both to s2 */

    /* Store mixed faces */
    movsd   %xmm4, (%rcx,%r9,8)         /* qm[7*i+v] */
    movsd   %xmm5, (%r8,%r9,8)          /* qp[7*i+v] */
    jmp     .Lnext_var

.Lset_to_s2:
    movsd   %xmm3, (%rcx,%r9,8)         /* qm = s2 */
    movsd   %xmm3, (%r8,%r9,8)          /* qp = s2 */

.Lnext_var:
    incq    %r9
    cmpq    $7, %r9
    jne     .Lvar_loop

    /* ---------- After all 7 variables, enforce minimum density and pressure ---------- */
    /* Density is variable 0, pressure is variable 4 */
    /* Load smalldens and smallpres */
    movsd   48(%rsp), %xmm0     /* smalldens */
    movsd   56(%rsp), %xmm1     /* smallpres */

    /* Density at qm[7*i+0] and qp[7*i+0] */
    movsd   (%rcx), %xmm2       /* qm density */
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%rcx)
    movsd   (%r8), %xmm2        /* qp density */
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%r8)

    /* Pressure at qm[7*i+4] and qp[7*i+4] (offset 4*8=32) */
    movsd   32(%rcx), %xmm2     /* qm pressure */
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rcx)
    movsd   32(%r8), %xmm2      /* qp pressure */
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%r8)

    /* Advance pointers for next cell */
    addq    $56, %rsi           /* q += 56 (7*8) */
    addq    $8,  %rdx           /* flat += 8 */
    addq    $56, %rcx           /* qm += 56 */
    addq    $56, %r8            /* qp += 56 */

    decq    %rdi
    jnz     .Lcell_loop

.Lend:
    addq    $80, %rsp
    ret

.size spark_weno, .-spark_weno
