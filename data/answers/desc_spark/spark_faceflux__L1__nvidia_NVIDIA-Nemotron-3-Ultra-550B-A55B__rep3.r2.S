.section .rodata
.align 32
.LC_0p85:         .double 0.85
.LC_0p75:         .double 0.75
.LC_0p25:         .double 0.25
.LC_1e_99:        .double 1e-99
.LC_1e_36:        .double 1e-36
.LC_13_12:        .double 1.0833333333333333
.LC_1_4:          .double 0.25
.LC_0p1:          .double 0.1
.LC_0p6:          .double 0.6
.LC_0p3:          .double 0.3
.LC_1:            .double 1.0
.LC_0:            .double 0.0
.LC_2:            .double 2.0
.LC_3:            .double 3.0
.LC_4:            .double 4.0
.LC_5:            .double 5.0
.LC_6:            .double 6.0
.LC_7:            .double 7.0
.LC_11:           .double 11.0
.LC_0p1666:       .double 0.16666666666666666
.LC_0p85_0p75:    .double 0.10
.LC_0p75_0p25:    .double 0.50
.LC_abs_mask:     .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LC_half:         .double 0.5
.LC_mhalf:        .double -0.5
.LC_6_0:          .double 6.0
.LC_0p5:          .double 0.5
.LC_13:           .double 13.0
.LC_7_0:          .double 7.0
.LC_11_0:         .double 11.0
.LC_2_0:          .double 2.0
.LC_5_0:          .double 5.0

.text
.globl spark_faceflux
.type spark_faceflux, @function
spark_faceflux:
    /* Prologue */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save XMM6-XMM15 */
    subq    $160, %rsp
    movaps  %xmm6, (%rsp)
    movaps  %xmm7, 16(%rsp)
    movaps  %xmm8, 32(%rsp)
    movaps  %xmm9, 48(%rsp)
    movaps  %xmm10, 64(%rsp)
    movaps  %xmm11, 80(%rsp)
    movaps  %xmm12, 96(%rsp)
    movaps  %xmm13, 112(%rsp)
    movaps  %xmm14, 128(%rsp)
    movaps  %xmm15, 144(%rsp)

    /* Store double arguments */
    subq    $32, %rsp
    movsd   %xmm0, (%rsp)          /* tiny */
    movsd   %xmm1, 8(%rsp)         /* smalldens */
    movsd   %xmm2, 16(%rsp)        /* smallpres */
    movsd   %xmm3, 24(%rsp)        /* cvisc */

    /* Integer arguments */
    movq    %rdi, %r13             /* n */
    movq    %rsi, %r14             /* q */
    movq    %rdx, %r15             /* shock */
    movq    %rcx, %rbx             /* hybrid */
    movq    %r8, %r10              /* flux */

    /* q_base = q + 224 */
    leaq    224(%r14), %r11

    /* Allocate flat array: (n+2) doubles */
    movq    %r13, %rax
    addq    $2, %rax
    salq    $3, %rax
    addq    $31, %rax
    andq    $-32, %rax
    subq    %rax, %rsp
    movq    %rsp, %r12             /* flat_base */

    /* Allocate left array: (n+2)*7 doubles */
    movq    %r13, %rax
    addq    $2, %rax
    imulq   $56, %rax
    addq    $31, %rax
    andq    $-32, %rax
    subq    %rax, %rsp
    movq    %rsp, %r9              /* left_base */

    /* Allocate right array: (n+2)*7 doubles */
    movq    %r13, %rax
    addq    $2, %rax
    imulq   $56, %rax
    addq    $31, %rax
    andq    $-32, %rax
    subq    %rax, %rsp
    movq    %rsp, %r8              /* right_base */

    /* Allocate temporary space for scalars (200 bytes) */
    subq    $200, %rsp

    /* ========== Step 1: Compute flat[c] for c = -1 .. n ========== */
    movq    $-1, %rcx              /* c = -1 */
.Lflat_loop:
    cmpq    %r13, %rcx
    jg      .Lflat_done

    /* m = 1.0 */
    movsd   .LC_1(%rip), %xmm0
    movsd   %xmm0, (%rsp)          /* store m at rsp */

    /* j loop: j = c-1, c, c+1 */
    movq    %rcx, %rdx
    subq    $1, %rdx
    movl    $3, %r8d
.Lflat_inner:
    /* base address of cell j */
    imulq   $56, %rdx, %rax
    addq    %r11, %rax

    /* Load p[j-1], p[j+1] */
    movsd   -24(%rax), %xmm1       /* p_jm1 */
    movsd   88(%rax), %xmm2        /* p_jp1 */
    subsd   %xmm1, %xmm2
    andpd   .LC_abs_mask(%rip), %xmm2   /* d1 = |p_jp1 - p_jm1| */

    /* Load p[j-2], p[j+2] */
    movsd   -80(%rax), %xmm1       /* p_jm2 */
    movsd   144(%rax), %xmm3       /* p_jp2 */
    subsd   %xmm1, %xmm3
    andpd   .LC_abs_mask(%rip), %xmm3   /* d2 = |p_jp2 - p_jm2| */

    /* beta = d1 / max(d2, 1e-99) */
    movapd  %xmm2, %xmm1           /* save d1 */
    maxsd   %xmm9, %xmm3
    divsd   %xmm3, %xmm2           /* xmm2 = beta */

    /* Load p[j], gamma[j] */
    movsd   32(%rax), %xmm3        /* p_j */
    movsd   40(%rax), %xmm4        /* gamma_j */
    mulsd   %xmm3, %xmm4           /* gamma_j * p_j */
    divsd   %xmm4, %xmm1           /* xmm1 = z = d1/(gamma*p) */

    /* g = max(0, min(1, (0.85 - beta) / 0.10)) */
    movsd   .LC_0p85(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   .LC_0p85_0p75(%rip), %xmm3
    minsd   .LC_1(%rip), %xmm3
    maxsd   .LC_0(%rip), %xmm3     /* g in xmm3 */

    /* if u[j+1] < u[j-1]: g = max(g, min(1, (0.75 - z) / 0.50)); else g = 1 */
    movsd   -48(%rax), %xmm2       /* u_jm1 */
    movsd   64(%rax), %xmm4        /* u_jp1 */
    ucomisd %xmm4, %xmm2
    jae     .Lset_g1
    movsd   .LC_0p75(%rip), %xmm2
    subsd   %xmm1, %xmm2
    divsd   .LC_0p75_0p25(%rip), %xmm2
    minsd   .LC_1(%rip), %xmm2
    maxsd   .LC_0(%rip), %xmm2
    maxsd   %xmm2, %xmm3
    jmp     .Lg_done
.Lset_g1:
    movsd   .LC_1(%rip), %xmm3
.Lg_done:
    /* m = min(m, g) */
    movsd   (%rsp), %xmm0
    minsd   %xmm3, %xmm0
    movsd   %xmm0, (%rsp)

    addq    $1, %rdx
    dec     %r8d
    jnz     .Lflat_inner

    /* Store flat[c] = m */
    movsd   (%rsp), %xmm0
    leaq    8(%r12,%rcx,8), %rax
    movsd   %xmm0, (%rax)

    incq    %rcx
    jmp     .Lflat_loop
.Lflat_done:

    /* ========== Step 2: Compute left[c] and right[c] for c = -1 .. n ========== */
    movq    $-1, %rcx
.Lstep2_loop:
    cmpq    %r13, %rcx
    jg      .Lstep2_done

    xorl    %r8d, %r8d             /* k = 0 */
.Lstep2_kloop:
    cmpb    $7, %r8b
    jge     .Lstep2_kdone

    /* Load s0..s4 for variable k from cells c-2..c+2 */
    movq    %rcx, %rdx
    subq    $2, %rdx
    imulq   $56, %rdx, %rax
    addq    %r11, %rax
    movsd   (%rax,%r8,8), %xmm0
    movsd   %xmm0, 0(%rsp)         /* s0 */

    movq    %rcx, %rdx
    subq    $1, %rdx
    imulq   $56, %rdx, %rax
    addq    %r11, %rax
    movsd   (%rax,%r8,8), %xmm0
    movsd   %xmm0, 8(%rsp)         /* s1 */

    movq    %rcx, %rdx
    imulq   $56, %rdx, %rax
    addq    %r11, %rax
    movsd   (%rax,%r8,8), %xmm0
    movsd   %xmm0, 16(%rsp)        /* s2 */

    movq    %rcx, %rdx
    addq    $1, %rdx
    imulq   $56, %rdx, %rax
    addq    %r11, %rax
    movsd   (%rax,%r8,8), %xmm0
    movsd   %xmm0, 24(%rsp)        /* s3 */

    movq    %rcx, %rdx
    addq    $2, %rdx
    imulq   $56, %rdx, %rax
    addq    %r11, %rax
    movsd   (%rax,%r8,8), %xmm0
    movsd   %xmm0, 32(%rsp)        /* s4 */

    /* Compute b1 */
    movsd   0(%rsp), %xmm0         /* s0 */
    movsd   8(%rsp), %xmm1         /* s1 */
    movsd   16(%rsp), %xmm2        /* s2 */
    movapd  %xmm0, %xmm3
    mulsd   .LC_2(%rip), %xmm1
    subsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3           /* s0 - 2*s1 + s2 */
    mulsd   %xmm3, %xmm3
    mulsd   .LC_13_12(%rip), %xmm3 /* 13/12 * (...)^2 */

    movapd  %xmm0, %xmm4
    mulsd   .LC_4(%rip), %xmm1
    subsd   %xmm1, %xmm4
    mulsd   .LC_3(%rip), %xmm2
    addsd   %xmm2, %xmm4           /* s0 - 4*s1 + 3*s2 */
    mulsd   %xmm4, %xmm4
    mulsd   .LC_1_4(%rip), %xmm4

    addsd   %xmm4, %xmm3           /* b1 */
    movsd   %xmm3, 40(%rsp)        /* b1 */

    /* b2 */
    movsd   8(%rsp), %xmm0         /* s1 */
    movsd   16(%rsp), %xmm1        /* s2 */
    movsd   24(%rsp), %xmm2        /* s3 */
    movapd  %xmm0, %xmm3
    mulsd   .LC_2(%rip), %xmm1
    subsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3           /* s1 - 2*s2 + s3 */
    mulsd   %xmm3, %xmm3
    mulsd   .LC_13_12(%rip), %xmm3

    movapd  %xmm0, %xmm4
    subsd   %xmm2, %xmm4           /* s1 - s3 */
    mulsd   %xmm4, %xmm4
    mulsd   .LC_1_4(%rip), %xmm4

    addsd   %xmm4, %xmm3           /* b2 */
    movsd   %xmm3, 48(%rsp)        /* b2 */

    /* b3 */
    movsd   16(%rsp), %xmm0        /* s2 */
    movsd   24(%rsp), %xmm1        /* s3 */
    movsd   32(%rsp), %xmm2        /* s4 */
    movapd  %xmm0, %xmm3
    mulsd   .LC_2(%rip), %xmm1
    subsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3           /* s2 - 2*s3 + s4 */
    mulsd   %xmm3, %xmm3
    mulsd   .LC_13_12(%rip), %xmm3

    mulsd   .LC_3(%rip), %xmm0
    mulsd   .LC_4(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0           /* 3*s2 - 4*s3 + s4 */
    mulsd   %xmm0, %xmm0
    mulsd   .LC_1_4(%rip), %xmm0

    addsd   %xmm0, %xmm3           /* b3 */
    movsd   %xmm3, 56(%rsp)        /* b3 */

    /* tau = |b1 - b3| */
    movsd   40(%rsp), %xmm0
    subsd   56(%rsp), %xmm0
    andpd   .LC_abs_mask(%rip), %xmm0
    movsd   %xmm0, 64(%rsp)        /* tau */

    /* c1 = 1 + tau/(b1+1e-36) */
    movsd   40(%rsp), %xmm0
    addsd   .LC_1e_36(%rip), %xmm0
    movsd   64(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .LC_1(%rip), %xmm1
    movsd   %xmm1, 72(%rsp)        /* c1 */

    /* c2 */
    movsd   48(%rsp), %xmm0
    addsd   .LC_1e_36(%rip), %xmm0
    movsd   64(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .LC_1(%rip), %xmm1
    movsd   %xmm1, 80(%rsp)        /* c2 */

    /* c3 */
    movsd   56(%rsp), %xmm0
    addsd   .LC_1e_36(%rip), %xmm0
    movsd   64(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .LC_1(%rip), %xmm1
    movsd   %xmm1, 88(%rsp)        /* c3 */

    /* Right weights: a = d*c with d=(0.1,0.6,0.3) */
    movsd   72(%rsp), %xmm0
    mulsd   .LC_0p1(%rip), %xmm0   /* a1 */
    movsd   80(%rsp), %xmm1
    mulsd   .LC_0p6(%rip), %xmm1   /* a2 */
    movsd   88(%rsp), %xmm2
    mulsd   .LC_0p3(%rip), %xmm2   /* a3 */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0           /* sum_a */
    movsd   %xmm0, 96(%rsp)        /* sum_a */

    movsd   72(%rsp), %xmm0
    mulsd   .LC_0p1(%rip), %xmm0
    divsd   96(%rsp), %xmm0        /* w1 */
    movsd   %xmm0, 104(%rsp)

    movsd   80(%rsp), %xmm0
    mulsd   .LC_0p6(%rip), %xmm0
    divsd   96(%rsp), %xmm0        /* w2 */
    movsd   %xmm0, 112(%rsp)

    movsd   88(%rsp), %xmm0
    mulsd   .LC_0p3(%rip), %xmm0
    divsd   96(%rsp), %xmm0        /* w3 */
    movsd   %xmm0, 120(%rsp)

    /* Compute right state r */
    /* term1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd   0(%rsp), %xmm0
    mulsd   .LC_2(%rip), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   .LC_7(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   .LC_11(%rip), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_0p1666(%rip), %xmm0
    mulsd   104(%rsp), %xmm0       /* w1 * term1 */

    /* term2 = (-s1 + 5*s2 + 2*s3)/6 */
    movsd   8(%rsp), %xmm1
    mulsd   .LC_mhalf(%rip), %xmm1
    movsd   16(%rsp), %xmm2
    mulsd   .LC_5(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%rsp), %xmm2
    mulsd   .LC_2(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC_0p1666(%rip), %xmm1
    mulsd   112(%rsp), %xmm1       /* w2 * term2 */

    /* term3 = (2*s2 + 5*s3 - s4)/6 */
    movsd   16(%rsp), %xmm2
    mulsd   .LC_2(%rip), %xmm2
    movsd   24(%rsp), %xmm3
    mulsd   .LC_5(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   32(%rsp), %xmm3
    mulsd   .LC_mhalf(%rip), %xmm3
    addsd   %xmm3, %xmm2
    mulsd   .LC_0p1666(%rip), %xmm2
    mulsd   120(%rsp), %xmm2       /* w3 * term3 */

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0           /* r in xmm0 */

    /* Left weights: d=(0.3,0.6,0.1) */
    movsd   72(%rsp), %xmm1
    mulsd   .LC_0p3(%rip), %xmm1   /* a1 */
    movsd   80(%rsp), %xmm2
    mulsd   .LC_0p6(%rip), %xmm2   /* a2 */
    movsd   88(%rsp), %xmm3
    mulsd   .LC_0p1(%rip), %xmm3   /* a3 */
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1           /* sum_a */
    movsd   %xmm1, 96(%rsp)

    movsd   72(%rsp), %xmm1
    mulsd   .LC_0p3(%rip), %xmm1
    divsd   96(%rsp), %xmm1        /* w1 */
    movsd   %xmm1, 104(%rsp)

    movsd   80(%rsp), %xmm1
    mulsd   .LC_0p6(%rip), %xmm1
    divsd   96(%rsp), %xmm1        /* w2 */
    movsd   %xmm1, 112(%rsp)

    movsd   88(%rsp), %xmm1
    mulsd   .LC_0p1(%rip), %xmm1
    divsd   96(%rsp), %xmm1        /* w3 */
    movsd   %xmm1, 120(%rsp)

    /* Compute left state l */
    /* term1 = (-s0 + 5*s1 + 2*s2)/6 */
    movsd   0(%rsp), %xmm1
    mulsd   .LC_mhalf(%rip), %xmm1
    movsd   8(%rsp), %xmm2
    mulsd   .LC_5(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   16(%rsp), %xmm2
    mulsd   .LC_2(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC_0p1666(%rip), %xmm1
    mulsd   104(%rsp), %xmm1

    /* term2 = (2*s1 + 5*s2 - s3)/6 */
    movsd   8(%rsp), %xmm2
    mulsd   .LC_2(%rip), %xmm2
    movsd   16(%rsp), %xmm3
    mulsd   .LC_5(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   24(%rsp), %xmm3
    mulsd   .LC_mhalf(%rip), %xmm3
    addsd   %xmm3, %xmm2
    mulsd   .LC_0p1666(%rip), %xmm2
    mulsd   112(%rsp), %xmm2

    /* term3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd   16(%rsp), %xmm3
    mulsd   .LC_11(%rip), %xmm3
    movsd   24(%rsp), %xmm4
    mulsd   .LC_7(%rip), %xmm4
    subsd   %xmm4, %xmm3
    movsd   32(%rsp), %xmm4
    mulsd   .LC_2(%rip), %xmm4
    addsd   %xmm4, %xmm3
    mulsd   .LC_0p1666(%rip), %xmm3
    mulsd   120(%rsp), %xmm3

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1           /* l in xmm1 */

    /* Apply flattening: r = flat[c]*r + (1-flat[c])*s2; l = flat[c]*l + (1-flat[c])*s2 */
    movsd   8(%r12,%rcx,8), %xmm2  /* flat[c] */
    movsd   .LC_1(%rip), %xmm4
    subsd   %xmm2, %xmm4           /* 1-flat */

    /* r = flat*r + (1-flat)*s2 */
    movsd   16(%rsp), %xmm5        /* s2 */
    mulsd   %xmm2, %xmm0           /* flat*r */
    mulsd   %xmm4, %xmm5           /* (1-flat)*s2 */
    addsd   %xmm5, %xmm0           /* new r */

    /* l = flat*l + (1-flat)*s2 */
    mulsd   %xmm2, %xmm1
    movsd   16(%rsp), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm1           /* new l */

    /* if (r - s2)*(s2 - l) <= 0: r = s2, l = s2 */
    movsd   16(%rsp), %xmm2        /* s2 */
    movapd  %xmm0, %xmm3
    subsd   %xmm2, %xmm3           /* r - s2 */
    movapd  %xmm2, %xmm4
    subsd   %xmm1, %xmm4           /* s2 - l */
    mulsd   %xmm4, %xmm3
    ucomisd .LC_0(%rip), %xmm3
    jg      .Lskip_flatten
    movsd   %xmm2, %xmm0           /* r = s2 */
    movsd   %xmm2, %xmm1           /* l = s2 */
.Lskip_flatten:

    /* Store right[c][k] and left[c][k] */
    leaq    (%r8,%rcx,8), %rax
    leaq    56(%rax), %rax
    leaq    (%rax,%r8,8), %rax
    movsd   %xmm0, (%rax)          /* right[c][k] */

    leaq    (%r9,%rcx,8), %rax
    leaq    56(%rax), %rax
    leaq    (%rax,%r8,8), %rax
    movsd   %xmm1, (%rax)          /* left[c][k] */

    incq    %r8                    /* k++ */
    jmp     .Lstep2_kloop
.Lstep2_kdone:
    /* After all k for this c, enforce rho >= smalldens and p >= smallpres in left[c] and right[c] */
    movsd   -232(%rbp), %xmm2      /* smalldens */
    movsd   -224(%rbp), %xmm3      /* smallpres */

    /* For right[c]: rho at k=0, p at k=4 */
    leaq    (%r8,%rcx,8), %rax
    leaq    56(%rax), %rax         /* base of right[c] */
    movsd   (%rax), %xmm0          /* rho */
    maxsd   %xmm2, %xmm0
    movsd   %xmm0, (%rax)
    movsd   32(%rax), %xmm0        /* p (k=4 offset 32) */
    maxsd   %xmm3, %xmm0
    movsd   %xmm0, 32(%rax)

    /* For left[c] */
    leaq    (%r9,%rcx,8), %rax
    leaq    56(%rax), %rax
    movsd   (%rax), %xmm0
    maxsd   %xmm2, %xmm0
    movsd   %xmm0, (%rax)
    movsd   32(%rax), %xmm0
    maxsd   %xmm3, %xmm0
    movsd   %xmm0, 32(%rax)

    incq    %rcx
    jmp     .Lstep2_loop
.Lstep2_done:

    /* ========== Step 3: Riemann flux for each face f = 0 .. n ========== */
    movq    $0, %rcx               /* f = 0 */
.Lstep3_loop:
    cmpq    %r13, %rcx
    jg      .Lstep3_done

    /* Load L = right[f-1] (7 values) */
    leaq    (%r8,%rcx,8), %rax
    imulq   $7, %rcx, %rdx         /* f*7 */
    leaq    (%r8,%rdx,8), %rax     /* right[f-1] base */
    movsd   (%rax), %xmm0
    movsd   %xmm0, 128(%rsp)       /* rho_L */
    movsd   8(%rax), %xmm0
    movsd   %xmm0, 136(%rsp)       /* u_L */
    movsd   16(%rax), %xmm0
    movsd   %xmm0, 144(%rsp)       /* v_L */
    movsd   24(%rax), %xmm0
    movsd   %xmm0, 152(%rsp)       /* w_L */
    movsd   32(%rax), %xmm0
    movsd   %xmm0, 160(%rsp)       /* p_L */
    movsd   40(%rax), %xmm0
    movsd   %xmm0, 168(%rsp)       /* gamma_L */
    movsd   48(%rax), %xmm0
    movsd   %xmm0, 176(%rsp)       /* re_L */

    /* Load R = left[f] (cell f) */
    leaq    (%r9,%rcx,8), %rax
    imulq   $7, %rcx, %rdx
    leaq    (%r9,%rdx,8), %rax     /* left[f] base */
    movsd   (%rax), %xmm0
    movsd   %xmm0, 184(%rsp)       /* rho_R */
    movsd   8(%rax), %xmm0
    movsd   %xmm0, 192(%rsp)       /* u_R */
    movsd   16(%rax), %xmm0
    movsd   %xmm0, 200(%rsp)       /* v_R */
    movsd   24(%rax), %xmm0
    movsd   %xmm0, 208(%rsp)       /* w_R */
    movsd   32(%rax), %xmm0
    movsd   %xmm0, 216(%rsp)       /* p_R */
    movsd   40(%rax), %xmm0
    movsd   %xmm0, 224(%rsp)       /* gamma_R */
    movsd   48(%rax), %xmm0
    movsd   %xmm0, 232(%rsp)       /* re_R */

    /* Check if any rho_L, rho_R, p_L, p_R in (0, tiny) */
    movsd   -240(%rbp), %xmm4      /* tiny */
    movsd   128(%rsp), %xmm0       /* rho_L */
    ucomisd %xmm4, %xmm0
    jbe     .Lcheck_rho_R
    ucomisd .LC_0(%rip), %xmm0
    jbe     .Lcheck_rho_R
    jmp     .Lzero_flux
.Lcheck_rho_R:
    movsd   184(%rsp), %xmm0       /* rho_R */
    ucomisd %xmm4, %xmm0
    jbe     .Lcheck_p_L
    ucomisd .LC_0(%rip), %xmm0
    jbe     .Lcheck_p_L
    jmp     .Lzero_flux
.Lcheck_p_L:
    movsd   160(%rsp), %xmm0       /* p_L */
    ucomisd %xmm4, %xmm0
    jbe     .Lcheck_p_R
    ucomisd .LC_0(%rip), %xmm0
    jbe     .Lcheck_p_R
    jmp     .Lzero_flux
.Lcheck_p_R:
    movsd   216(%rsp), %xmm0       /* p_R */
    ucomisd %xmm4, %xmm0
    jbe     .Lcompute_flux
    ucomisd .LC_0(%rip), %xmm0
    jbe     .Lcompute_flux
    jmp     .Lzero_flux

.Lzero_flux:
    /* Set flux[f] = 0 for 5 components */
    leaq    (%r10,%rcx,8), %rax
    imulq   $5, %rcx, %rdx
    leaq    (%r10,%rdx,8), %rax
    movsd   .LC_0(%rip), %xmm0
    movsd   %xmm0, (%rax)
    movsd   %xmm0, 8(%rax)
    movsd   %xmm0, 16(%rax)
    movsd   %xmm0, 24(%rax)
    movsd   %xmm0, 32(%rax)
    jmp     .Lstep3_next

.Lcompute_flux:
    /* Compute c_K = sqrt(gamma_K * p_K / rho_K) */
    /* L */
    movsd   168(%rsp), %xmm0       /* gamma_L */
    mulsd   160(%rsp), %xmm0       /* gamma_L * p_L */
    divsd   128(%rsp), %xmm0       /* / rho_L */
    sqrtsd  %xmm0, %xmm0           /* c_L */
    movsd   %xmm0, 240(%rsp)
    /* R */
    movsd   224(%rsp), %xmm0       /* gamma_R */
    mulsd   216(%rsp), %xmm0
    divsd   184(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0           /* c_R */
    movsd   %xmm0, 248(%rsp)

    /* SL = min(u_L - c_L, u_R - c_R) */
    movsd   136(%rsp), %xmm0       /* u_L */
    subsd   240(%rsp), %xmm0       /* u_L - c_L */
    movsd   192(%rsp), %xmm1       /* u_R */
    subsd   248(%rsp), %xmm1       /* u_R - c_R */
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 256(%rsp)       /* SL */

    /* SR = max(u_L + c_L, u_R + c_R) */
    movsd   136(%rsp), %xmm0
    addsd   240(%rsp), %xmm0
    movsd   192(%rsp), %xmm1
    addsd   248(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 264(%rsp)       /* SR */

    /* E_K = 0.5*rho_K*(u_K^2+v_K^2+w_K^2) + re_K */
    /* L */
    movsd   136(%rsp), %xmm0       /* u_L */
    mulsd   %xmm0, %xmm0
    movsd   144(%rsp), %xmm1       /* v_L */
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   152(%rsp), %xmm1       /* w_L */
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   128(%rsp), %xmm0       /* rho_L * (u^2+v^2+w^2) */
    mulsd   .LC_half(%rip), %xmm0
    addsd   176(%rsp), %xmm0       /* + re_L */
    movsd   %xmm0, 272(%rsp)       /* E_L */

    /* R */
    movsd   192(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   200(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   208(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   184(%rsp), %xmm0
    mulsd   .LC_half(%rip), %xmm0
    addsd   232(%rsp), %xmm0
    movsd   %xmm0, 280(%rsp)       /* E_R */

    /* F_L components */
    movsd   128(%rsp), %xmm0       /* rho_L */
    mulsd   136(%rsp), %xmm0       /* rho_L*u_L -> F_L[0] */
    movsd   %xmm0, 288(%rsp)

    movsd   128(%rsp), %xmm1       /* rho_L */
    mulsd   136(%rsp), %xmm1       /* rho_L*u_L */
    mulsd   136(%rsp), %xmm1       /* rho_L*u_L^2 */
    addsd   160(%rsp), %xmm1       /* + p_L -> F_L[1] */
    movsd   %xmm1, 296(%rsp)

    movsd   128(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1       /* rho_L*u_L */
    mulsd   144(%rsp), %xmm1       /* * v_L -> F_L[2] */
    movsd   %xmm1, 304(%rsp)

    movsd   128(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1
    mulsd   152(%rsp), %xmm1       /* * w_L -> F_L[3] */
    movsd   %xmm1, 312(%rsp)

    movsd   272(%rsp), %xmm1       /* E_L */
    addsd   160(%rsp), %xmm1       /* E_L + p_L */
    mulsd   136(%rsp), %xmm1       /* * u_L -> F_L[4] */
    movsd   %xmm1, 320(%rsp)

    /* F_R components */
    movsd   184(%rsp), %xmm0       /* rho_R */
    mulsd   192(%rsp), %xmm0       /* rho_R*u_R */
    movsd   %xmm0, 328(%rsp)       /* F_R[0] */

    movsd   184(%rsp), %xmm1
    mulsd   192(%rsp), %xmm1
    mulsd   192(%rsp), %xmm1
    addsd   216(%rsp), %xmm1
    movsd   %xmm1, 336(%rsp)       /* F_R[1] */

    movsd   184(%rsp), %xmm1
    mulsd   192(%rsp), %xmm1
    mulsd   200(%rsp), %xmm1
    movsd   %xmm1, 344(%rsp)       /* F_R[2] */

    movsd   184(%rsp), %xmm1
    mulsd   192(%rsp), %xmm1
    mulsd   208(%rsp), %xmm1
    movsd   %xmm1, 352(%rsp)       /* F_R[3] */

    movsd   280(%rsp), %xmm1       /* E_R */
    addsd   216(%rsp), %xmm1
    mulsd   192(%rsp), %xmm1
    movsd   %xmm1, 360(%rsp)       /* F_R[4] */

    /* Hybrid flux */
    testq   %rbx, %rbx
    jz      .Lno_hybrid
    /* Check shock[f-1] or shock[f] */
    movq    %r15, %rax             /* shock base */
    movslq  (%rax,%rcx,8), %rdx    /* shock[f] */
    movslq  8(%rax,%rcx,8), %rax   /* shock[f+1] */
    testq   %rdx, %rdx
    jnz     .Lhybrid
    testq   %rax, %rax
    jz      .Lno_hybrid
.Lhybrid:
    /* Hybrid flux formula */
    movsd   256(%rsp), %xmm0       /* SL */
    ucomisd .LC_0(%rip), %xmm0
    ja      .Lflux_FL
    movsd   264(%rsp), %xmm0       /* SR */
    ucomisd .LC_0(%rip), %xmm0
    jb      .Lflux_FR
    /* Else compute HLL flux */
    movsd   264(%rsp), %xmm0       /* SR */
    movsd   256(%rsp), %xmm1       /* SL */
    subsd   %xmm1, %xmm0           /* SR - SL */
    movsd   %xmm0, 368(%rsp)       /* denom */

    /* Compute all five components */
    /* Component 0 */
    movsd   264(%rsp), %xmm0
    mulsd   288(%rsp), %xmm0
    movsd   256(%rsp), %xmm1
    mulsd   328(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   184(%rsp), %xmm1       /* rho_R */
    subsd   128(%rsp), %xmm1       /* rho_R - rho_L */
    mulsd   264(%rsp), %xmm1
    mulsd   256(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   368(%rsp), %xmm0
    movsd   %xmm0, 376(%rsp)       /* F[0] */

    /* Component 1 */
    movsd   264(%rsp), %xmm0
    mulsd   296(%rsp), %xmm0
    movsd   256(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   184(%rsp), %xmm1
    mulsd   192(%rsp), %xmm1       /* rho_R*u_R */
    movsd   128(%rsp), %xmm2
    mulsd   136(%rsp), %xmm2       /* rho_L*u_L */
    subsd   %xmm2, %xmm1
    mulsd   264(%rsp), %xmm1
    mulsd   256(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   368(%rsp), %xmm0
    movsd   %xmm0, 384(%rsp)       /* F[1] */

    /* Component 2 */
    movsd   264(%rsp), %xmm0
    mulsd   304(%rsp), %xmm0
    movsd   256(%rsp), %xmm1
    mulsd   344(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   184(%rsp), %xmm1
    mulsd   200(%rsp), %xmm1
    movsd   128(%rsp), %xmm2
    mulsd   144(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   264(%rsp), %xmm1
    mulsd   256(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   368(%rsp), %xmm0
    movsd   %xmm0, 392(%rsp)       /* F[2] */

    /* Component 3 */
    movsd   264(%rsp), %xmm0
    mulsd   312(%rsp), %xmm0
    movsd   256(%rsp), %xmm1
    mulsd   352(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   184(%rsp), %xmm1
    mulsd   208(%rsp), %xmm1
    movsd   128(%rsp), %xmm2
    mulsd   152(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   264(%rsp), %xmm1
    mulsd   256(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   368(%rsp), %xmm0
    movsd   %xmm0, 400(%rsp)       /* F[3] */

    /* Component 4 */
    movsd   264(%rsp), %xmm0
    mulsd   320(%rsp), %xmm0
    movsd   256(%rsp), %xmm1
    mulsd   360(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   280(%rsp), %xmm1       /* E_R */
    subsd   272(%rsp), %xmm1       /* E_R - E_L */
    mulsd   264(%rsp), %xmm1
    mulsd   256(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   368(%rsp), %xmm0
    movsd   %xmm0, 408(%rsp)       /* F[4] */

    jmp     .Lflux_done

.Lflux_FL:
    /* F = F_L */
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 376(%rsp)
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 384(%rsp)
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 392(%rsp)
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 400(%rsp)
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, 408(%rsp)
    jmp     .Lflux_done

.Lflux_FR:
    /* F = F_R */
    movsd   328(%rsp), %xmm0
    movsd   %xmm0, 376(%rsp)
    movsd   336(%rsp), %xmm0
    movsd   %xmm0, 384(%rsp)
    movsd   344(%rsp), %xmm0
    movsd   %xmm0, 392(%rsp)
    movsd   352(%rsp), %xmm0
    movsd   %xmm0, 400(%rsp)
    movsd   360(%rsp), %xmm0
    movsd   %xmm0, 408(%rsp)
    jmp     .Lflux_done

.Lno_hybrid:
    /* Non-hybrid: if SL >= 0: F = F_L; else if SR <= 0: F = F_R; else HLLC */
    movsd   256(%rsp), %xmm0       /* SL */
    ucomisd .LC_0(%rip), %xmm0
    jae     .Lflux_FL
    movsd   264(%rsp), %xmm0       /* SR */
    ucomisd .LC_0(%rip), %xmm0
    jbe     .Lflux_FR
    /* HLLC flux */
    /* Compute qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) / (rho_R*(SR - u_R) - rho_L*(SL - u_L)) */
    movsd   184(%rsp), %xmm0       /* rho_R */
    mulsd   192(%rsp), %xmm0       /* rho_R*u_R */
    movsd   264(%rsp), %xmm1       /* SR */
    subsd   192(%rsp), %xmm1       /* SR - u_R */
    mulsd   %xmm1, %xmm0           /* rho_R*u_R*(SR - u_R) */

    movsd   128(%rsp), %xmm1       /* rho_L */
    mulsd   136(%rsp), %xmm1       /* rho_L*u_L */
    movsd   256(%rsp), %xmm2       /* SL */
    subsd   136(%rsp), %xmm2       /* SL - u_L */
    mulsd   %xmm2, %xmm1           /* rho_L*u_L*(SL - u_L) */

    subsd   %xmm1, %xmm0
    movsd   160(%rsp), %xmm1       /* p_L */
    addsd   %xmm1, %xmm0
    movsd   216(%rsp), %xmm1       /* p_R */
    subsd   %xmm1, %xmm0           /* numerator */

    movsd   184(%rsp), %xmm1       /* rho_R */
    mulsd   264(%rsp), %xmm1       /* rho_R*SR */
    movsd   184(%rsp), %xmm2
    mulsd   192(%rsp), %xmm2       /* rho_R*u_R */
    subsd   %xmm2, %xmm1           /* rho_R*(SR - u_R) */

    movsd   128(%rsp), %xmm2       /* rho_L */
    mulsd   256(%rsp), %xmm2       /* rho_L*SL */
    movsd   128(%rsp), %xmm3
    mulsd   136(%rsp), %xmm3       /* rho_L*u_L */
    subsd   %xmm3, %xmm2           /* rho_L*(SL - u_L) */

    subsd   %xmm2, %xmm1           /* denominator */
    divsd   %xmm1, %xmm0           /* qs */
    movsd   %xmm0, 368(%rsp)       /* qs */

    /* ps = rho_L*(SL - u_L)*(qs - u_L) + p_L */
    movsd   256(%rsp), %xmm1       /* SL */
    subsd   136(%rsp), %xmm1       /* SL - u_L */
    movsd   128(%rsp), %xmm2       /* rho_L */
    mulsd   %xmm1, %xmm2           /* rho_L*(SL - u_L) */
    movsd   368(%rsp), %xmm1       /* qs */
    subsd   136(%rsp), %xmm1       /* qs - u_L */
    mulsd   %xmm1, %xmm2
    addsd   160(%rsp), %xmm2       /* ps */
    movsd   %xmm2, 376(%rsp)       /* ps */

    /* if qs >= 0: K = L, S = SL; else if SR >= 0: K = R, S = SR; else F = F_R */
    ucomisd .LC_0(%rip), %xmm0
    jae     .Luse_L
    movsd   264(%rsp), %xmm0       /* SR */
    ucomisd .LC_0(%rip), %xmm0
    jae     .Luse_R
    /* F = F_R */
    jmp     .Lflux_FR

.Luse_L:
    /* K = L, S = SL */
    movsd   128(%rsp), %xmm0       /* rho_K */
    movsd   136(%rsp), %xmm1       /* u_K */
    movsd   144(%rsp), %xmm2       /* v_K */
    movsd   152(%rsp), %xmm3       /* w_K */
    movsd   272(%rsp), %xmm4       /* E_K */
    movsd   160(%rsp), %xmm5       /* p_K */
    movsd   256(%rsp), %xmm6       /* S */
    jmp     .Lcompute_star

.Luse_R:
    /* K = R, S = SR */
    movsd   184(%rsp), %xmm0       /* rho_K */
    movsd   192(%rsp), %xmm1       /* u_K */
    movsd   200(%rsp), %xmm2       /* v_K */
    movsd   208(%rsp), %xmm3       /* w_K */
    movsd   280(%rsp), %xmm4       /* E_K */
    movsd   216(%rsp), %xmm5       /* p_K */
    movsd   264(%rsp), %xmm6       /* S */

.Lcompute_star:
    /* d = S - qs */
    movsd   368(%rsp), %xmm7       /* qs */
    movapd  %xmm6, %xmm7
    subsd   368(%rsp), %xmm7       /* d */

    /* S - u_K */
    movapd  %xmm6, %xmm8
    subsd   %xmm1, %xmm8           /* S - u_K */

    /* rho_K*(S - u_K)/d */
    movapd  %xmm0, %xmm9
    mulsd   %xmm8, %xmm9
    divsd   %xmm7, %xmm9           /* Us[0] */
    movsd   %xmm9, 416(%rsp)

    /* rho_K*(S - u_K)/d * qs */
    movapd  %xmm9, %xmm10
    mulsd   %xmm7? Wait, qs is in memory 368(%rsp). Use xmm7 for qs? Actually xmm7 is d. Let's load qs.
    movsd   368(%rsp), %xmm10
    mulsd   %xmm10, %xmm9          /* Us[1] */
    movsd   %xmm9, 424(%rsp)

    /* rho_K*v_K*(S - u_K)/d */
    movapd  %xmm0, %xmm9
    mulsd   %xmm2, %xmm9
    mulsd   %xmm8, %xmm9
    divsd   %xmm7, %xmm9           /* Us[2] */
    movsd   %xmm9, 432(%rsp)

    /* rho_K*w_K*(S - u_K)/d */
    movapd  %xmm0, %xmm9
    mulsd   %xmm3, %xmm9
    mulsd   %xmm8, %xmm9
    divsd   %xmm7, %xmm9           /* Us[3] */
    movsd   %xmm9, 440(%rsp)

    /* E_K*(S - u_K)/d + (ps*qs - p_K*u_K)/d */
    movapd  %xmm4, %xmm9
    mulsd   %xmm8, %xmm9
    divsd   %xmm7, %xmm9           /* E_K*(S - u_K)/d */
    /* ps*qs - p_K*u_K */
    movsd   376(%rsp), %xmm10      /* ps */
    mulsd   368(%rsp), %xmm10      /* ps*qs */
    movapd  %xmm5, %xmm11          /* p_K */
    mulsd   %xmm1, %xmm11          /* p_K*u_K */
    subsd   %xmm11, %xmm10
    divsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm9          /* Us[4] */
    movsd   %xmm9, 448(%rsp)

    /* F = F_K + S*(Us - U_K) */
    /* Component 0 */
    movsd   %xmm0, %xmm9           /* rho_K */
    mulsd   %xmm1, %xmm9           /* rho_K*u_K = F_K[0] */
    movsd   416(%rsp), %xmm10      /* Us[0] */
    movsd   %xmm0, %xmm11          /* rho_K = U_K[0] */
    subsd   %xmm11, %xmm10         /* Us[0] - U_K[0] */
    mulsd   %xmm6, %xmm10          /* S*(Us-U_K) */
    addsd   %xmm10, %xmm9          /* F[0] */
    movsd   %xmm9, 376(%rsp)       /* F[0] */

    /* Component 1 */
    movsd   %xmm0, %xmm9
    mulsd   %xmm1, %xmm9           /* rho_K*u_K */
    mulsd   %xmm1, %xmm9           /* rho_K*u_K^2 */
    addsd   %xmm5, %xmm9           /* + p_K = F_K[1] */
    movsd   424(%rsp), %xmm10      /* Us[1] */
    movsd   %xmm0, %xmm11
    mulsd   %xmm1, %xmm11          /* rho_K*u_K = U_K[1] */
    subsd   %xmm11, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 384(%rsp)       /* F[1] */

    /* Component 2 */
    movsd   %xmm0, %xmm9
    mulsd   %xmm1, %xmm9
    mulsd   %xmm2, %xmm9           /* F_K[2] */
    movsd   432(%rsp), %xmm10
    movsd   %xmm0, %xmm11
    mulsd   %xmm2, %xmm11          /* U_K[2] */
    subsd   %xmm11, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 392(%rsp)       /* F[2] */

    /* Component 3 */
    movsd   %xmm0, %xmm9
    mulsd   %xmm1, %xmm9
    mulsd   %xmm3, %xmm9           /* F_K[3] */
    movsd   440(%rsp), %xmm10
    movsd   %xmm0, %xmm11
    mulsd   %xmm3, %xmm11          /* U_K[3] */
    subsd   %xmm11, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 400(%rsp)       /* F[3] */

    /* Component 4 */
    movsd   %xmm4, %xmm9           /* E_K */
    addsd   %xmm5, %xmm9           /* E_K + p_K */
    mulsd   %xmm1, %xmm9           /* F_K[4] */
    movsd   448(%rsp), %xmm10
    movsd   %xmm4, %xmm11          /* E_K = U_K[4] */
    subsd   %xmm11, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 408(%rsp)       /* F[4] */

    jmp     .Lflux_done

.Lflux_done:
    /* Store flux for face f */
    leaq    (%r10,%rcx,8), %rax
    imulq   $5, %rcx, %rdx
    leaq    (%r10,%rdx,8), %rax
    movsd   376(%rsp), %xmm0
    movsd   %xmm0, (%rax)
    movsd   384(%rsp), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   392(%rsp), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   400(%rsp), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   408(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)

.Lstep3_next:
    incq    %rcx
    jmp     .Lstep3_loop
.Lstep3_done:

    /* ========== Step 4: Artificial viscosity ========== */
    movq    $0, %rcx               /* f = 0 */
.Lstep4_loop:
    cmpq    %r13, %rcx
    jg      .Lstep4_done

    /* nu = cvisc * max(-(u_B - u_A), 0) */
    /* u_A = cell f-1 u, u_B = cell f u */
    movq    %rcx, %rdx
    subq    $1, %rdx
    imulq   $56, %rdx, %rax
    addq    %r11, %rax
    movsd   8(%rax), %xmm0         /* u_A */
    movq    %rcx, %rdx
    imulq   $56, %rdx, %rax
    addq    %r11, %rax
    movsd   8(%rax), %xmm1         /* u_B */
    subsd   %xmm0, %xmm1           /* u_B - u_A */
    mulsd   .LC_mhalf(%rip), %xmm1 /* -(u_B - u_A) */
    maxsd   .LC_0(%rip), %xmm1     /* max(..., 0) */
    movsd   -216(%rbp), %xmm0      /* cvisc */
    mulsd   %xmm0, %xmm1           /* nu */
    movsd   %xmm1, 456(%rsp)       /* nu */

    /* C_A = (rho_A, rho_A*u_A, rho_A*v_A, rho_A*w_A, rho_A*0.5*(u_A^2+v_A^2+w_A^2) + re_A) */
    movq    %rcx, %rdx
    subq    $1, %rdx
    imulq   $56, %rdx, %rax
    addq    %r11, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 464(%rsp)       /* C_A[0] */
    mulsd   8(%rax), %xmm0
    movsd   %xmm0, 472(%rsp)       /* C_A[1] */
    movsd   (%rax), %xmm0
    mulsd   16(%rax), %xmm0
    movsd   %xmm0, 480(%rsp)       /* C_A[2] */
    movsd   (%rax), %xmm0
    mulsd   24(%rax), %xmm0
    movsd   %xmm0, 488(%rsp)       /* C_A[3] */
    movsd   8(%rax), %xmm0         /* u_A */
    mulsd   %xmm0, %xmm0
    movsd   16(%rax), %xmm1        /* v_A */
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rax), %xmm1        /* w_A */
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    movsd   (%rax), %xmm1          /* rho_A */
    mulsd   %xmm1, %xmm0
    addsd   48(%rax), %xmm0        /* + re_A */
    movsd   %xmm0, 496(%rsp)       /* C_A[4] */

    /* C_B similarly for cell f */
    movq    %rcx, %rdx
    imulq   $56, %rdx, %rax
    addq    %r11, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 504(%rsp)       /* C_B[0] */
    mulsd   8(%rax), %xmm0
    movsd   %xmm0, 512(%rsp)       /* C_B[1] */
    movsd   (%rax), %xmm0
    mulsd   16(%rax), %xmm0
    movsd   %xmm0, 520(%rsp)       /* C_B[2] */
    movsd   (%rax), %xmm0
    mulsd   24(%rax), %xmm0
    movsd   %xmm0, 528(%rsp)       /* C_B[3] */
    movsd   8(%rax), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rax), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rax), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .LC_half(%rip), %xmm0
    movsd   (%rax), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   48(%rax), %xmm0
    movsd   %xmm0, 536(%rsp)       /* C_B[4] */

    /* flux[f] += nu * (C_A - C_B) */
    leaq    (%r10,%rcx,8), %rax
    imulq   $5, %rcx, %rdx
    leaq    (%r10,%rdx,8), %rax
    movsd   456(%rsp), %xmm0       /* nu */
    /* component 0 */
    movsd   464(%rsp), %xmm1
    subsd   504(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rax), %xmm1
    movsd   %xmm1, (%rax)
    /* component 1 */
    movsd   472(%rsp), %xmm1
    subsd   512(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   8(%rax), %xmm1
    movsd   %xmm1, 8(%rax)
    /* component 2 */
    movsd   480(%rsp), %xmm1
    subsd   520(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   16(%rax), %xmm1
    movsd   %xmm1, 16(%rax)
    /* component 3 */
    movsd   488(%rsp), %xmm1
    subsd   528(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   24(%rax), %xmm1
    movsd   %xmm1, 24(%rax)
    /* component 4 */
    movsd   496(%rsp), %xmm1
    subsd   536(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%rax), %xmm1
    movsd   %xmm1, 32(%rax)

    incq    %rcx
    jmp     .Lstep4_loop
.Lstep4_done:

    /* Epilogue: restore registers and return */
    /* Deallocate temporaries (200 bytes) */
    addq    $200, %rsp
    /* Deallocate right array */
    movq    %r13, %rax
    addq    $2, %rax
    imulq   $56, %rax
    addq    $31, %rax
    andq    $-32, %rax
    addq    %rax, %rsp
    /* Deallocate left array */
    movq    %r13, %rax
    addq    $2, %rax
    imulq   $56, %rax
    addq    $31, %rax
    andq    $-32, %rax
    addq    %rax, %rsp
    /* Deallocate flat array */
    movq    %r13, %rax
    addq    $2, %rax
    salq    $3, %rax
    addq    $31, %rax
    andq    $-32, %rax
    addq    %rax, %rsp
    /* Deallocate double arguments */
    addq    $32, %rsp
    /* Restore XMM6-XMM15 */
    movaps  (%rsp), %xmm6
    movaps  16(%rsp), %xmm7
    movaps  32(%rsp), %xmm8
    movaps  48(%rsp), %xmm9
    movaps  64(%rsp), %xmm10
    movaps  80(%rsp), %xmm11
    movaps  96(%rsp), %xmm12
    movaps  112(%rsp), %xmm13
    movaps  128(%rsp), %xmm14
    movaps  144(%rsp), %xmm15
    addq    $160, %rsp
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_faceflux, .-spark_faceflux
