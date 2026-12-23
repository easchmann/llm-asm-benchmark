/* spark_weno: WENO-style reconstruction of primitive variables.
 * GNU as, AT&T syntax, x86-64 SysV.
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp);
 *
 * Args: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
 *       rcx=qm, r8=qp.
 */

    .text
    .globl  spark_weno
    .type   spark_weno, @function

spark_weno:
    push    %r12
    push    %r13
    push    %r15
    sub     $96, %rsp               /* local slots, see offsets below */

    /* slot map (rsp-relative):
     *   0 B1, 8 B2, 16 B3, 24 TAU, 32 C1, 40 C2, 48 C3,
     *   56 F, 64 SMALLDENS, 72 SMALLPRES, 80 RR (raw right value)
     */

    test    %rdi, %rdi
    jle     .Ldone

    movsd   %xmm0, 64(%rsp)
    movsd   %xmm1, 72(%rsp)
    mov     %rdi, %r13              /* r13 = n */
    xor     %r12, %r12              /* r12 = i */

.Lcell:
    cmp     %r13, %r12
    jae     .Ldone

    mov     %r12, %rax
    imul    $56, %rax, %rax         /* 7 doubles per cell = 56 bytes */
    lea     (%rsi,%rax), %r9        /* r9  -> q[7*i]  (cell i-2) */
    lea     (%rcx,%rax), %r11       /* r11 -> qm[7*i] */
    lea     (%r8,%rax), %r15        /* r15 -> qp[7*i] */

    movsd   (%rdx,%r12,8), %xmm0   /* f = flat[i] */
    movsd   %xmm0, 56(%rsp)

    xor     %r10, %r10             /* r10 = v */

.Lvar:
    /* s0..s4 = variable v of cells i-2..i+2 */
    movsd   0(%r9,%r10,8), %xmm0
    movsd   56(%r9,%r10,8), %xmm1
    movsd   112(%r9,%r10,8), %xmm2
    movsd   168(%r9,%r10,8), %xmm3
    movsd   224(%r9,%r10,8), %xmm4

    /* ---- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 ---- */
    movapd  %xmm1, %xmm5
    addsd   %xmm1, %xmm5            /* 2s1 */
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6            /* s0-2s1+s2 */
    mulsd   %xmm6, %xmm6
    mulsd   c_1312(%rip), %xmm6
    movapd  %xmm1, %xmm7
    mulsd   c_4(%rip), %xmm7        /* 4s1 */
    movapd  %xmm0, %xmm8
    subsd   %xmm7, %xmm8            /* s0-4s1 */
    movapd  %xmm2, %xmm9
    mulsd   c_3(%rip), %xmm9        /* 3s2 */
    addsd   %xmm9, %xmm8            /* s0-4s1+3s2 */
    mulsd   %xmm8, %xmm8
    mulsd   c_q(%rip), %xmm8        /* 1/4 */
    addsd   %xmm8, %xmm6
    movsd   %xmm6, 0(%rsp)          /* B1 */

    /* ---- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ---- */
    movapd  %xmm2, %xmm5
    addsd   %xmm2, %xmm5            /* 2s2 */
    movapd  %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6            /* s1-2s2+s3 */
    mulsd   %xmm6, %xmm6
    mulsd   c_1312(%rip), %xmm6
    movapd  %xmm1, %xmm7
    subsd   %xmm3, %xmm7            /* s1-s3 */
    mulsd   %xmm7, %xmm7
    mulsd   c_q(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 8(%rsp)          /* B2 */

    /* ---- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ---- */
    movapd  %xmm3, %xmm5
    addsd   %xmm3, %xmm5            /* 2s3 */
    movapd  %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6            /* s2-2s3+s4 */
    mulsd   %xmm6, %xmm6
    mulsd   c_1312(%rip), %xmm6
    movapd  %xmm2, %xmm7
    mulsd   c_3(%rip), %xmm7        /* 3s2 */
    movapd  %xmm3, %xmm8
    mulsd   c_4(%rip), %xmm8        /* 4s3 */
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7            /* 3s2-4s3+s4 */
    mulsd   %xmm7, %xmm7
    mulsd   c_q(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 16(%rsp)         /* B3 */

    /* ---- tau = |b1 - b3| ---- */
    movsd   0(%rsp), %xmm5
    subsd   16(%rsp), %xmm5
    andpd   c_absmask(%rip), %xmm5
    movsd   %xmm5, 24(%rsp)         /* TAU */

    /* ---- ck = 1 + tau/(bk + 1e-36) ---- */
    movsd   0(%rsp), %xmm6
    addsd   c_eps(%rip), %xmm6
    movsd   24(%rsp), %xmm7
    divsd   %xmm6, %xmm7
    addsd   c_one(%rip), %xmm7
    movsd   %xmm7, 32(%rsp)         /* C1 */

    movsd   8(%rsp), %xmm6
    addsd   c_eps(%rip), %xmm6
    movsd   24(%rsp), %xmm7
    divsd   %xmm6, %xmm7
    addsd   c_one(%rip), %xmm7
    movsd   %xmm7, 40(%rsp)         /* C2 */

    movsd   16(%rsp), %xmm6
    addsd   c_eps(%rip), %xmm6
    movsd   24(%rsp), %xmm7
    divsd   %xmm6, %xmm7
    addsd   c_one(%rip), %xmm7
    movsd   %xmm7, 48(%rsp)         /* C3 */

    /* ================= RIGHT FACE ================= */
    /* weights: a = (0.1*c1, 0.6*c2, 0.3*c3), w = a / sum(a) */
    movsd   32(%rsp), %xmm8
    mulsd   c_dR1(%rip), %xmm8
    movsd   40(%rsp), %xmm9
    mulsd   c_d2(%rip), %xmm9
    movsd   48(%rsp), %xmm10
    mulsd   c_dR3(%rip), %xmm10
    movapd  %xmm8, %xmm11
    addsd   %xmm9, %xmm11
    addsd   %xmm10, %xmm11
    divsd   %xmm11, %xmm8           /* w1 */
    divsd   %xmm11, %xmm9           /* w2 */
    divsd   %xmm11, %xmm10          /* w3 */

    /* P0 = (2s0 - 7s1 + 11s2)/6 */
    movapd  %xmm0, %xmm12
    addsd   %xmm0, %xmm12           /* 2s0 */
    movapd  %xmm1, %xmm13
    mulsd   c_7(%rip), %xmm13       /* 7s1 */
    subsd   %xmm13, %xmm12
    movapd  %xmm2, %xmm13
    mulsd   c_11(%rip), %xmm13      /* 11s2 */
    addsd   %xmm13, %xmm12
    divsd   c_6(%rip), %xmm12

    /* P1 = (-s1 + 5s2 + 2s3)/6 */
    movapd  %xmm2, %xmm13
    mulsd   c_5(%rip), %xmm13       /* 5s2 */
    subsd   %xmm1, %xmm13
    movapd  %xmm3, %xmm15
    addsd   %xmm3, %xmm15           /* 2s3 */
    addsd   %xmm15, %xmm13
    divsd   c_6(%rip), %xmm13

    /* P2 = (2s2 + 5s3 - s4)/6 */
    movapd  %xmm2, %xmm14
    addsd   %xmm2, %xmm14           /* 2s2 */
    movapd  %xmm3, %xmm15
    mulsd   c_5(%rip), %xmm15       /* 5s3 */
    addsd   %xmm15, %xmm14
    subsd   %xmm4, %xmm14
    divsd   c_6(%rip), %xmm14

    mulsd   %xmm8, %xmm12
    mulsd   %xmm9, %xmm13
    mulsd   %xmm10, %xmm14
    addsd   %xmm13, %xmm12
    addsd   %xmm14, %xmm12          /* raw right value */
    movsd   %xmm12, 80(%rsp)        /* RR */

    /* ================= LEFT FACE ================= */
    /* weights: a = (0.3*c1, 0.6*c2, 0.1*c3) */
    movsd   32(%rsp), %xmm8
    mulsd   c_dL1(%rip), %xmm8
    movsd   40(%rsp), %xmm9
    mulsd   c_d2(%rip), %xmm9
    movsd   48(%rsp), %xmm10
    mulsd   c_dL3(%rip), %xmm10
    movapd  %xmm8, %xmm11
    addsd   %xmm9, %xmm11
    addsd   %xmm10, %xmm11
    divsd   %xmm11, %xmm8
    divsd   %xmm11, %xmm9
    divsd   %xmm11, %xmm10

    /* L0 = (-s0 + 5s1 + 2s2)/6 */
    movapd  %xmm1, %xmm12
    mulsd   c_5(%rip), %xmm12       /* 5s1 */
    subsd   %xmm0, %xmm12
    movapd  %xmm2, %xmm15
    addsd   %xmm2, %xmm15           /* 2s2 */
    addsd   %xmm15, %xmm12
    divsd   c_6(%rip), %xmm12

    /* L1 = (2s1 + 5s2 - s3)/6 */
    movapd  %xmm2, %xmm13
    mulsd   c_5(%rip), %xmm13       /* 5s2 */
    movapd  %xmm1, %xmm15
    addsd   %xmm1, %xmm15           /* 2s1 */
    addsd   %xmm15, %xmm13
    subsd   %xmm3, %xmm13
    divsd   c_6(%rip), %xmm13

    /* L2 = (11s2 - 7s3 + 2s4)/6 */
    movapd  %xmm2, %xmm14
    mulsd   c_11(%rip), %xmm14      /* 11s2 */
    movapd  %xmm3, %xmm15
    mulsd   c_7(%rip), %xmm15       /* 7s3 */
    subsd   %xmm15, %xmm14
    movapd  %xmm4, %xmm15
    addsd   %xmm4, %xmm15           /* 2s4 */
    addsd   %xmm15, %xmm14
    divsd   c_6(%rip), %xmm14

    mulsd   %xmm8, %xmm12
    mulsd   %xmm9, %xmm13
    mulsd   %xmm10, %xmm14
    addsd   %xmm13, %xmm12
    addsd   %xmm14, %xmm12          /* raw left value in xmm12 */

    /* ---- blend with s2 using flat ---- */
    movsd   56(%rsp), %xmm15        /* f */
    movsd   c_one(%rip), %xmm11
    subsd   %xmm15, %xmm11          /* 1-f */
    mulsd   %xmm2, %xmm11           /* (1-f)*s2 */

    mulsd   %xmm15, %xmm12          /* f*l */
    addsd   %xmm11, %xmm12          /* l */

    movsd   80(%rsp), %xmm9         /* raw r */
    mulsd   %xmm15, %xmm9           /* f*r */
    addsd   %xmm11, %xmm9           /* r */

    /* ---- monotonicity limiter: if (r-s2)*(s2-l) <= 0 then r=l=s2 ---- */
    movapd  %xmm9, %xmm5
    subsd   %xmm2, %xmm5            /* r - s2 */
    movapd  %xmm2, %xmm6
    subsd   %xmm12, %xmm6           /* s2 - l */
    mulsd   %xmm6, %xmm5
    xorpd   %xmm7, %xmm7
    ucomisd %xmm7, %xmm5
    jp      3f                      /* unordered: keep values */
    ja      3f                      /* product > 0: keep values */
    movapd  %xmm2, %xmm9
    movapd  %xmm2, %xmm12
3:
    movsd   %xmm9, (%r15,%r10,8)    /* qp[7*i+v] = r */
    movsd   %xmm12, (%r11,%r10,8)   /* qm[7*i+v] = l */

    inc     %r10
    cmp     $7, %r10
    jb      .Lvar

    /* ---- clamp density (index 0) and pressure (index 4) ---- */
    movsd   (%r11), %xmm0
    movsd   64(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11)
    movsd   32(%r11), %xmm0
    movsd   72(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r11)

    movsd   (%r15), %xmm0
    movsd   64(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15)
    movsd   32(%r15), %xmm0
    movsd   72(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r15)

    inc     %r12
    jmp     .Lcell

.Ldone:
    add     $96, %rsp
    pop     %r15
    pop     %r13
    pop     %r12
    ret

    .size   spark_weno, .-spark_weno

    .section .rodata
    .balign 16
c_absmask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
    .balign 8
c_one:    .double 1.0
c_3:      .double 3.0
c_4:      .double 4.0
c_5:      .double 5.0
c_6:      .double 6.0
c_7:      .double 7.0
c_11:     .double 11.0
c_q:      .double 0.25
c_1312:   .double 1.0833333333333333
c_eps:    .double 1e-36
c_dR1:    .double 0.1
c_d2:     .double 0.6
c_dR3:    .double 0.3
c_dL1:    .double 0.3
c_dL3:    .double 0.1

    .section .note.GNU-stack,"",@progbits
