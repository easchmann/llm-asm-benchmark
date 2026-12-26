/* ni_faceflux.S - x86-64 assembly implementation */
/* GNU Assembler, AT&T syntax, Linux System V ABI */

.section .rodata
.LC_abs_mask:      .quad 0x7fffffffffffffff  /* abs mask for double */
.LC_1e_99:         .double 1e-99
.LC_1e_36:         .double 1e-36
.LC_0p85:          .double 0.85
.LC_0p10:          .double 0.10
.LC_0p75:          .double 0.75
.LC_0p50:          .double 0.50
.LC_1:             .double 1.0
.LC_0:             .double 0.0
.LC_2:             .double 2.0
.LC_3:             .double 3.0
.LC_4:             .double 4.0
.LC_5:             .double 5.0
.LC_6:             .double 6.0
.LC_7:             .double 7.0
.LC_11:            .double 11.0
.LC_13_12:         .double 1.0833333333333333  /* 13/12 */
.LC_0p25:          .double 0.25
.LC_0p1:           .double 0.1
.LC_0p6:           .double 0.6
.LC_0p3:           .double 0.3
.LC_minus_1:       .double -1.0
.LC_0p5:           .double 0.5
.LC_56:            .quad 56                   /* cell stride in bytes */
.LC_40:            .quad 40                   /* flux stride in bytes */

.section .text
.global ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
       rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
       xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc */
    movq    %rdi, %rbx            /* rbx = n */
    movq    %rsi, %r13            /* r13 = q */
    movq    %rdx, %r14            /* r14 = shock */
    movq    %rcx, %r12            /* r12 = hybrid */
    movq    %r8,  %r15            /* r15 = flux */

    /* Save FP args to stack (32 bytes) */
    subq    $32, %rsp
    movsd   %xmm0, 0(%rsp)        /* tiny */
    movsd   %xmm1, 8(%rsp)        /* smalldens */
    movsd   %xmm2, 16(%rsp)       /* smallpres */
    movsd   %xmm3, 24(%rsp)       /* cvisc */

    /* Allocate temp arrays on stack:
       flat: (n+2) doubles
       left: (n+2)*7 doubles
       right: (n+2)*7 doubles
       spill: 24 doubles (192 bytes) for WENO/Riemann
       Total bytes = 8*(n+2) + 56*(n+2) + 56*(n+2) + 192 = 120*(n+2) + 192 */
    leaq    2(%rbx), %rax         /* rax = n+2 */
    imulq   $120, %rax, %rax      /* 120*(n+2) */
    addq    $192, %rax            /* + spill */
    addq    $31, %rax
    andq    $-32, %rax            /* align 32 */
    subq    %rax, %rsp            /* allocate */

    /* Set up pointers */
    leaq    32(%rsp), %rbp        /* rbp = flat base */
    leaq    (%rbp,%rbx,8), %r10   /* r10 = after flat */
    addq    $16, %r10             /* flat is (n+2)*8 bytes. left starts there. */
    leaq    (%r10,%rbx,56), %r11  /* r11 = right base (after left: 56*(n+2)) */
    /* Spill base at end of arrays */
    leaq    (%r11,%rbx,56), %r9   /* r9 = spill base (24 doubles = 192 bytes) */

    /* ============================================================
       Step 1: Flattening coefficient for c = -1 .. n (idx 0 .. n+1)
       ============================================================ */
    xorl    %ecx, %ecx            /* idx = 0 */
.Lflat_loop:
    cmpq    %rbx, %rcx
    jg      .Lflat_done           /* idx > n+1? */

    /* Compute q_off = 56 * idx */
    imulq   $56, %rcx, %rax
    /* Pressures: p[c-2] at q_off + 32, p[c-1] at q_off + 56+32=88, p[c] at q_off+112+32=144, p[c+1] at q_off+168+32=200, p[c+2] at q_off+224+32=256 */
    movsd   32(%r13,%rax), %xmm4    /* p_c-2 */
    movsd   88(%r13,%rax), %xmm5    /* p_c-1 */
    movsd   144(%r13,%rax), %xmm6   /* p_c */
    movsd   200(%r13,%rax), %xmm7   /* p_c+1 */
    movsd   256(%r13,%rax), %xmm8   /* p_c+2 */

    /* d1 = |p_c+1 - p_c-1| */
    movapd  %xmm7, %xmm9
    subsd   %xmm5, %xmm9
    andpd   .LC_abs_mask(%rip), %xmm9  /* xmm9 = d1 */

    /* d2 = |p_c+2 - p_c-2| */
    movapd  %xmm8, %xmm10
    subsd   %xmm4, %xmm10
    andpd   .LC_abs_mask(%rip), %xmm10 /* xmm10 = d2 */

    /* b = d1 / max(d2, 1e-99) */
    movsd   .LC_1e_99(%rip), %xmm11
    maxsd   %xmm11, %xmm10
    divsd   %xmm10, %xmm9              /* xmm9 = b */

    /* z = d1 / (gamma_c * p_c) */
    /* gamma at offset 40 from cell start. Cell c at q_off+112. Gamma at q_off+152 */
    movsd   152(%r13,%rax), %xmm11  /* gamma_c */
    mulsd   %xmm6, %xmm11              /* gamma_c * p_c */
    movapd  %xmm9, %xmm7               /* d1 */
    divsd   %xmm11, %xmm7              /* xmm7 = z */

    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movsd   .LC_0p85(%rip), %xmm11
    subsd   %xmm9, %xmm11
    divsd   .LC_0p10(%rip), %xmm11
    maxsd   .LC_0(%rip), %xmm11
    minsd   .LC_1(%rip), %xmm11        /* xmm11 = a */

    /* g = 1 */
    movsd   .LC_1(%rip), %xmm12        /* xmm12 = g */

    /* if u[c+1] < u[c]: g = max(a, min(1, (0.75 - z) / 0.50)) */
    /* u at offset 8. Cell c at q_off+112 -> u_c at q_off+120. u_c+1 at q_off+176 */
    movsd   120(%r13,%rax), %xmm13  /* u_c */
    movsd   176(%r13,%rax), %xmm14  /* u_c+1 */
    ucomisd %xmm14, %xmm13           /* compare u_c+1 < u_c? (xmm13 - xmm14) */
    jae     .Lflat_skip_g            /* if u_c+1 >= u_c skip (CF=0, ZF=0 -> JA/AE) */

    movsd   .LC_0p75(%rip), %xmm13
    subsd   %xmm7, %xmm13              /* 0.75 - z */
    divsd   .LC_0p50(%rip), %xmm13
    maxsd   %xmm11, %xmm13             /* max(a, ...) */
    minsd   .LC_1(%rip), %xmm13        /* min(1, ...) */
    movapd  %xmm13, %xmm12             /* g = result */
.Lflat_skip_g:
    /* flat = min(1, g) */
    minsd   .LC_1(%rip), %xmm12
    movsd   %xmm12, (%rbp,%rcx,8)      /* store flat[idx] */
    incq    %rcx
    jmp     .Lflat_loop
.Lflat_done:

    /* ============================================================
       Step 2: Face states (left/right) for c = -1 .. n, k = 0..6
       ============================================================ */
    xorl    %ecx, %ecx            /* idx = 0 */
.Lcell_loop:
    cmpq    %rbx, %rcx
    jg      .Lcell_done

    /* Load flat[idx] -> keep in xmm15 */
    movsd   (%rbp,%rcx,8), %xmm15

    /* Compute q_off = 56 * idx */
    imulq   $56, %rcx, %rax

    /* Loop k = 0..6 */
    xorl    %edx, %edx            /* k = 0 */
.Lvar_loop:
    /* Base address for variable k of cell c-2: q + q_off + 8*k */
    leaq    (%r13,%rax), %rsi
    leaq    (%rsi,%rdx,8), %rsi   /* rsi = q + q_off + 8*k */

    /* Load s0..s4 (cells c-2, c-1, c, c+1, c+2) */
    /* Offsets from cell c-2 base: 0, 56, 112, 168, 224 */
    movsd   0(%rsi), %xmm0      /* s0 */
    movsd   56(%rsi), %xmm1     /* s1 */
    movsd   112(%rsi), %xmm2    /* s2 */
    movsd   168(%rsi), %xmm3    /* s3 */
    movsd   224(%rsi), %xmm4    /* s4 */

    /* Spill s0..s4 to stack (slots 0-4) */
    movsd   %xmm0, 0(%r9)
    movsd   %xmm1, 8(%r9)
    movsd   %xmm2, 16(%r9)
    movsd   %xmm3, 24(%r9)
    movsd   %xmm4, 32(%r9)

    /* --- Compute R1, R2, R3 --- */
    /* R1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movapd  %xmm0, %xmm5
    mulsd   .LC_2(%rip), %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .LC_7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .LC_11(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .LC_6(%rip), %xmm5       /* R1 */

    /* R2 = (-s1 + 5*s2 + 2*s3)/6 */
    movapd  %xmm1, %xmm6
    mulsd   .LC_minus_1(%rip), %xmm6
    movapd  %xmm2, %xmm7
    mulsd   .LC_5(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm3, %xmm7
    mulsd   .LC_2(%rip), %xmm7
    addsd   %xmm7, %xmm6
    divsd   .LC_6(%rip), %xmm6       /* R2 */

    /* R3 = (2*s2 + 5*s3 - s4)/6 */
    movapd  %xmm2, %xmm7
    mulsd   .LC_2(%rip), %xmm7
    movapd  %xmm3, %xmm8
    mulsd   .LC_5(%rip), %xmm8
    addsd   %xmm8, %xmm7
    subsd   %xmm4, %xmm7
    divsd   .LC_6(%rip), %xmm7       /* R3 */

    /* Spill R1,R2,R3 (slots 5,6,7) */
    movsd   %xmm5, 40(%r9)
    movsd   %xmm6, 48(%r9)
    movsd   %xmm7, 56(%r9)

    /* --- Compute L1, L2, L3 --- */
    /* L1 = (-s0 + 5*s1 + 2*s2)/6 */
    movapd  %xmm0, %xmm8
    mulsd   .LC_minus_1(%rip), %xmm8
    movapd  %xmm1, %xmm9
    mulsd   .LC_5(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm2, %xmm9
    mulsd   .LC_2(%rip), %xmm9
    addsd   %xmm9, %xmm8
    divsd   .LC_6(%rip), %xmm8       /* L1 */

    /* L2 = (2*s1 + 5*s2 - s3)/6 */
    movapd  %xmm1, %xmm9
    mulsd   .LC_2(%rip), %xmm9
    movapd  %xmm2, %xmm10
    mulsd   .LC_5(%rip), %xmm10
    addsd   %xmm10, %xmm9
    subsd   %xmm3, %xmm9
    divsd   .LC_6(%rip), %xmm9       /* L2 */

    /* L3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movapd  %xmm2, %xmm10
    mulsd   .LC_11(%rip), %xmm10
    movapd  %xmm3, %xmm11
    mulsd   .LC_7(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movapd  %xmm4, %xmm11
    mulsd   .LC_2(%rip), %xmm11
    addsd   %xmm11, %xmm10
    divsd   .LC_6(%rip), %xmm10      /* L3 */

    /* Spill L1,L2,L3 (slots 8,9,10) */
    movsd   %xmm8, 64(%r9)
    movsd   %xmm9, 72(%r9)
    movsd   %xmm10, 80(%r9)

    /* --- Smoothness indicators b1, b2, b3 --- */
    /* b1 = 13/12*(s0-2s1+s2)^2 + 0.25*(s0-4s1+3s2)^2 */
    movsd   0(%r9), %xmm0      /* s0 */
    movsd   8(%r9), %xmm1      /* s1 */
    movsd   16(%r9), %xmm2     /* s2 */
    movapd  %xmm0, %xmm11
    movapd  %xmm1, %xmm12
    mulsd   .LC_2(%rip), %xmm12
    subsd   %xmm12, %xmm11
    addsd   %xmm2, %xmm11            /* s0-2s1+s2 */
    mulsd   %xmm11, %xmm11
    mulsd   .LC_13_12(%rip), %xmm11

    movapd  %xmm0, %xmm12
    movapd  %xmm1, %xmm13
    mulsd   .LC_4(%rip), %xmm13
    subsd   %xmm13, %xmm12
    movapd  %xmm2, %xmm13
    mulsd   .LC_3(%rip), %xmm13
    addsd   %xmm13, %xmm12           /* s0-4s1+3s2 */
    mulsd   %xmm12, %xmm12
    mulsd   .LC_0p25(%rip), %xmm12
    addsd   %xmm12, %xmm11           /* b1 in xmm11 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 0.25*(s1-s3)^2 */
    movsd   8(%r9), %xmm0      /* s1 */
    movsd   16(%r9), %xmm1     /* s2 */
    movsd   24(%r9), %xmm2     /* s3 */
    movapd  %xmm0, %xmm12
    movapd  %xmm1, %xmm13
    mulsd   .LC_2(%rip), %xmm13
    subsd   %xmm13, %xmm12
    addsd   %xmm2, %xmm12            /* s1-2s2+s3 */
    mulsd   %xmm12, %xmm12
    mulsd   .LC_13_12(%rip), %xmm12

    movapd  %xmm0, %xmm13
    subsd   %xmm2, %xmm13            /* s1-s3 */
    mulsd   %xmm13, %xmm13
    mulsd   .LC_0p25(%rip), %xmm13
    addsd   %xmm13, %xmm12           /* b2 in xmm12 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 0.25*(3s2-4s3+s4)^2 */
    movsd   16(%r9), %xmm0     /* s2 */
    movsd   24(%r9), %xmm1     /* s3 */
    movsd   32(%r9), %xmm2     /* s4 */
    movapd  %xmm0, %xmm13
    movapd  %xmm1, %xmm14
    mulsd   .LC_2(%rip), %xmm14
    subsd   %xmm14, %xmm13
    addsd   %xmm2, %xmm13            /* s2-2s3+s4 */
    mulsd   %xmm13, %xmm13
    mulsd   .LC_13_12(%rip), %xmm13

    movapd  %xmm0, %xmm14
    mulsd   .LC_3(%rip), %xmm14
    movapd  %xmm1, %xmm0
    mulsd   .LC_4(%rip), %xmm0
    subsd   %xmm0, %xmm14
    addsd   %xmm2, %xmm14            /* 3s2-4s3+s4 */
    mulsd   %xmm14, %xmm14
    mulsd   .LC_0p25(%rip), %xmm14
    addsd   %xmm14, %xmm13           /* b3 in xmm13 */

    /* Spill b1,b2,b3 (slots 11,12,13) */
    movsd   %xmm11, 88(%r9)
    movsd   %xmm12, 96(%r9)
    movsd   %xmm13, 104(%r9)

    /* --- Weights --- */
    /* tau = |b1 - b3| */
    movsd   88(%r9), %xmm11   /* b1 */
    movsd   104(%r9), %xmm13  /* b3 */
    movapd  %xmm11, %xmm14
    subsd   %xmm13, %xmm14
    andpd   .LC_abs_mask(%rip), %xmm14  /* tau in xmm14 */
    movsd   %xmm14, 112(%r9)            /* spill tau (slot 14) */

    /* ck = 1 + tau/(bk + 1e-36) */
    movsd   .LC_1e_36(%rip), %xmm0
    addsd   88(%r9), %xmm0      /* b1+eps */
    movsd   112(%r9), %xmm14    /* tau */
    divsd   %xmm0, %xmm14
    addsd   .LC_1(%rip), %xmm14 /* c1 */
    movsd   %xmm14, 120(%r9)    /* spill c1 (slot 15) */

    movsd   .LC_1e_36(%rip), %xmm0
    addsd   96(%r9), %xmm0      /* b2+eps */
    movsd   112(%r9), %xmm14    /* tau */
    divsd   %xmm0, %xmm14
    addsd   .LC_1(%rip), %xmm14 /* c2 */
    movsd   %xmm14, 128(%r9)    /* spill c2 (slot 16) */

    movsd   .LC_1e_36(%rip), %xmm0
    addsd   104(%r9), %xmm0     /* b3+eps */
    movsd   112(%r9), %xmm14    /* tau */
    divsd   %xmm0, %xmm14
    addsd   .LC_1(%rip), %xmm14 /* c3 */
    movsd   %xmm14, 136(%r9)    /* spill c3 (slot 17) */

    /* Right weights: w = (0.1, 0.6, 0.3) * c; normalize */
    movsd   120(%r9), %xmm11   /* c1 */
    movsd   128(%r9), %xmm12   /* c2 */
    movsd   136(%r9), %xmm13   /* c3 */
    movapd  %xmm11, %xmm0
    mulsd   .LC_0p1(%rip), %xmm0     /* w1 */
    movapd  %xmm12, %xmm1
    mulsd   .LC_0p6(%rip), %xmm1     /* w2 */
    movapd  %xmm13, %xmm2
    mulsd   .LC_0p3(%rip), %xmm2     /* w3 */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0             /* sum_w in xmm0 */
    divsd   %xmm0, %xmm1             /* w2_n */
    divsd   %xmm0, %xmm2             /* w3_n */
    divsd   %xmm0, %xmm11            /* w1_n (in xmm11) */

    /* r = w1*R1 + w2*R2 + w3*R3 */
    movsd   40(%r9), %xmm0     /* R1 */
    mulsd   %xmm11, %xmm0
    movsd   48(%r9), %xmm14    /* R2 */
    mulsd   %xmm1, %xmm14
    addsd   %xmm14, %xmm0
    movsd   56(%r9), %xmm14    /* R3 */
    mulsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm0      /* r in xmm0 */
    movsd   %xmm0, 144(%r9)    /* spill r (slot 18) */

    /* Left weights: w = (0.3, 0.6, 0.1) * c; normalize */
    movsd   120(%r9), %xmm11   /* c1 */
    movsd   128(%r9), %xmm12   /* c2 */
    movsd   136(%r9), %xmm13   /* c3 */
    movapd  %xmm11, %xmm0
    mulsd   .LC_0p3(%rip), %xmm0     /* w1 */
    movapd  %xmm12, %xmm1
    mulsd   .LC_0p6(%rip), %xmm1     /* w2 */
    movapd  %xmm13, %xmm2
    mulsd   .LC_0p1(%rip), %xmm2     /* w3 */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0             /* sum_w */
    divsd   %xmm0, %xmm1
    divsd   %xmm0, %xmm2
    divsd   %xmm0, %xmm11

    /* l = w1*L1 + w2*L2 + w3*L3 */
    movsd   64(%r9), %xmm0     /* L1 */
    mulsd   %xmm11, %xmm0
    movsd   72(%r9), %xmm14    /* L2 */
    mulsd   %xmm1, %xmm14
    addsd   %xmm14, %xmm0
    movsd   80(%r9), %xmm14    /* L3 */
    mulsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm0      /* l in xmm0 */
    movsd   %xmm0, 152(%r9)    /* spill l (slot 19) */

    /* Flatten: l = flat*l + (1-flat)*s2; r = flat*r + (1-flat)*s2 */
    movsd   16(%r9), %xmm1     /* s2 */
    movapd  %xmm15, %xmm2      /* flat */
    movsd   152(%r9), %xmm0    /* l */
    mulsd   %xmm2, %xmm0       /* flat*l */
    movapd  %xmm15, %xmm3
    subsd   .LC_1(%rip), %xmm3 /* flat-1 */
    mulsd   %xmm1, %xmm3       /* (flat-1)*s2 */
    addsd   %xmm3, %xmm0       /* l_new */
    movsd   %xmm0, 152(%r9)    /* store l_new */

    movsd   144(%r9), %xmm0    /* r */
    mulsd   %xmm2, %xmm0       /* flat*r */
    movapd  %xmm15, %xmm3
    subsd   .LC_1(%rip), %xmm3
    mulsd   %xmm1, %xmm3       /* (flat-1)*s2 */
    addsd   %xmm3, %xmm0       /* r_new */
    movsd   %xmm0, 144(%r9)    /* store r_new */

    /* Minmod-like: if (r - s2)*(s2 - l) <= 0: l = s2, r = s2 */
    movsd   144(%r9), %xmm0    /* r */
    subsd   %xmm1, %xmm0       /* r - s2 */
    movsd   152(%r9), %xmm2    /* l */
    movapd  %xmm1, %xmm3       /* s2 */
    subsd   %xmm2, %xmm3       /* s2 - l */
    mulsd   %xmm3, %xmm0       /* (r-s2)*(s2-l) */
    ucomisd %xmm0, .LC_0(%rip)  /* compare with 0 */
    jg      .Lstore_lr         /* if > 0, keep */
    movsd   16(%r9), %xmm0     /* s2 */
    movsd   %xmm0, 144(%r9)    /* r = s2 */
    movsd   %xmm0, 152(%r9)    /* l = s2 */

.Lstore_lr:
    /* Apply bounds: rho >= smalldens, p >= smallpres */
    /* k=0 (rho), k=4 (p) */
    /* Load smalldens, smallpres */
    movsd   8(%rsp), %xmm10    /* smalldens */
    movsd   16(%rsp), %xmm11   /* smallpres */

    /* Left state: left[idx*7 + k] */
    /* left base r10, idx in rcx, k in rdx. Offset = 56*idx + 8*k */
    leaq    (%r10,%rcx,56), %rdi
    leaq    (%rdi,%rdx,8), %rdi

    movsd   152(%r9), %xmm0    /* l */
    /* Check k for bounds */
    cmpq    $0, %rdx
    je      .Lleft_rho
    cmpq    $4, %rdx
    je      .Lleft_p
    jmp     .Lleft_store

.Lleft_rho:
    maxsd   %xmm10, %xmm0
    jmp     .Lleft_store
.Lleft_p:
    maxsd   %xmm11, %xmm0
.Lleft_store:
    movsd   %xmm0, (%rdi)

    /* Right state: right[idx*7 + k] */
    leaq    (%r11,%rcx,56), %rdi
    leaq    (%rdi,%rdx,8), %rdi

    movsd   144(%r9), %xmm0    /* r */
    cmpq    $0, %rdx
    je      .Lright_rho
    cmpq    $4, %rdx
    je      .Lright_p
    jmp     .Lright_store

.Lright_rho:
    maxsd   %xmm10, %xmm0
    jmp     .Lright_store
.Lright_p:
    maxsd   %xmm11, %xmm0
.Lright_store:
    movsd   %xmm0, (%rdi)

    /* Next variable */
    incq    %rdx
    cmpq    $7, %rdx
    jne     .Lvar_loop

    /* Next cell */
    incq    %rcx
    jmp     .Lcell_loop
.Lcell_done:

    /* ============================================================
       Step 3: Riemann Flux for f = 0 .. n
       ============================================================ */
    xorq    %rcx, %rcx            /* f = 0 */
.Lriemann_loop:
    cmpq    %rbx, %rcx
    jg      .Lriemann_done

    /* L = right[f] (cell f-1), R = left[f+1] (cell f) */
    imulq   $56, %rcx, %rax
    leaq    (%r11,%rax), %rsi     /* L state */
    leaq    56(%r10,%rax), %rdi   /* R state */

    /* Load L: rho, u, v, w, p, gamma, re */
    movsd   0(%rsi), %xmm0    /* rho_L */
    movsd   8(%rsi), %xmm1    /* u_L */
    movsd   16(%rsi), %xmm2   /* v_L */
    movsd   24(%rsi), %xmm3   /* w_L */
    movsd   32(%rsi), %xmm4   /* p_L */
    movsd   40(%rsi), %xmm5   /* gamma_L */
    movsd   48(%rsi), %xmm6   /* re_L */

    /* Load R */
    movsd   0(%rdi), %xmm7    /* rho_R */
    movsd   8(%rdi), %xmm8    /* u_R */
    movsd   16(%rdi), %xmm9   /* v_R */
    movsd   24(%rdi), %xmm10  /* w_R */
    movsd   32(%rdi), %xmm11  /* p_R */
    movsd   40(%rdi), %xmm12  /* gamma_R */
    movsd   48(%rdi), %xmm13  /* re_R */

    /* Check tiny */
    movsd   0(%rsp), %xmm14   /* tiny */
    movapd  %xmm0, %xmm15
    minsd   %xmm7, %xmm15     /* min(rho_L, rho_R) */
    minsd   %xmm4, %xmm15     /* min(p_L) */
    minsd   %xmm11, %xmm15    /* min(p_R) */
    ucomisd %xmm15, %xmm14    /* if min < tiny -> zero flux (xmm14 - xmm15) */
    ja      .Lriemann_zero_flux

    /* Compute sound speeds c = sqrt(gamma * p / rho) */
    movapd  %xmm5, %xmm14
    mulsd   %xmm4, %xmm14
    divsd   %xmm0, %xmm14
    sqrtsd  %xmm14, %xmm14    /* c_L in xmm14 */

    movapd  %xmm12, %xmm15
    mulsd   %xmm11, %xmm15
    divsd   %xmm7, %xmm15
    sqrtsd  %xmm15, %xmm15    /* c_R in xmm15 */

    /* SL = min(u_L - c_L, u_R - c_R) */
    movapd  %xmm1, %xmm0
    subsd   %xmm14, %xmm0     /* u_L - c_L */
    movapd  %xmm8, %xmm1
    subsd   %xmm15, %xmm1     /* u_R - c_R */
    minsd   %xmm1, %xmm0      /* SL in xmm0 */

    /* SR = max(u_L + c_L, u_R + c_R) */
    movapd  %xmm1, %xmm1      /* u_L (was u_R-c_R, reload) */
    movsd   8(%rsi), %xmm1    /* u_L */
    addsd   %xmm14, %xmm1     /* u_L + c_L */
    movapd  %xmm8, %xmm2
    addsd   %xmm15, %xmm2     /* u_R + c_R */
    maxsd   %xmm2, %xmm1      /* SR in xmm1 */

    /* Spill SL, SR to stack (slots 0,1) */
    movsd   %xmm0, 0(%r9)
    movsd   %xmm1, 8(%r9)

    /* Compute U_L, F_L at spill slots 2..11 (U_L: 5, F_L: 5) */
    /* U_L = (rho, rho*u, rho*v, rho*w, 0.5*rho*(u^2+v^2+w^2) + re) */
    movapd  %xmm0, %xmm5      /* rho_L (xmm0) */
    mulsd   %xmm1, %xmm5      /* rho*u -> xmm5 */
    movapd  %xmm0, %xmm6
    mulsd   %xmm2, %xmm6      /* rho*v -> xmm6 */
    movapd  %xmm0, %xmm7
    mulsd   %xmm3, %xmm7      /* rho*w -> xmm7 */
    /* E = 0.5*rho*(u^2+v^2+w^2) + re */
    movapd  %xmm1, %xmm8
    mulsd   %xmm1, %xmm8      /* u^2 */
    movapd  %xmm2, %xmm9
    mulsd   %xmm2, %xmm9      /* v^2 */
    addsd   %xmm9, %xmm8
    movapd  %xmm3, %xmm9
    mulsd   %xmm3, %xmm9      /* w^2 */
    addsd   %xmm9, %xmm8
    mulsd   .LC_0p5(%rip), %xmm8
    mulsd   %xmm0, %xmm8
    addsd   %xmm6, %xmm8      /* re_L was in xmm6? No, re_L in xmm6 originally. Overwritten. */
    /* Need re_L. Reload from stack? We have it in xmm6 before overwrite? No xmm6 used for rho*v. */
    /* re_L is in 48(%rsi). Reload. */
    movsd   48(%rsi), %xmm6   /* re_L */
    addsd   %xmm6, %xmm8      /* E_L in xmm8 */
    /* Store U_L at 16(%r9) */
    movsd   %xmm0, 16(%r9)    /* rho */
    movsd   %xmm5, 24(%r9)    /* rho*u */
    movsd   %xmm6, 32(%r9)    /* rho*v (wait, xmm6 is re_L now) */
    /* Fix: U_L components: rho, rho*u, rho*v, rho*w, E */
    movsd   16(%rsi), %xmm6   /* v_L */
    movapd  %xmm0, %xmm9
    mulsd   %xmm6, %xmm9      /* rho*v */
    movsd   %xmm9, 32(%r9)
    movsd   24(%rsi), %xmm6   /* w_L */
    movapd  %xmm0, %xmm9
    mulsd   %xmm6, %xmm9      /* rho*w */
    movsd   %xmm9, 40(%r9)
    movsd   %xmm8, 48(%r9)    /* E */

    /* Compute F_L at 56(%r9) */
    /* F = U * u; F[1] += p; F[4] = (U[4] + p) * u */
    movsd   16(%r9), %xmm0    /* rho */
    movsd   24(%r9), %xmm5    /* rho*u */
    movsd   32(%r9), %xmm6    /* rho*v */
    movsd   40(%r9), %xmm7    /* rho*w */
    movsd   48(%r9), %xmm8    /* E */
    movsd   8(%rsi), %xmm1    /* u_L */
    movsd   32(%rsi), %xmm4   /* p_L */
    movapd  %xmm0, %xmm9
    mulsd   %xmm1, %xmm9      /* F_mass = rho*u */
    movapd  %xmm5, %xmm10
    mulsd   %xmm1, %xmm10     /* F_momx = rho*u*u */
    addsd   %xmm4, %xmm10     /* + p_L */
    movapd  %xmm6, %xmm11
    mulsd   %xmm1, %xmm11     /* F_momy = rho*v*u */
    movapd  %xmm7, %xmm12
    mulsd   %xmm1, %xmm12     /* F_momz = rho*w*u */
    movapd  %xmm8, %xmm13
    addsd   %xmm4, %xmm13     /* E + p */
    mulsd   %xmm1, %xmm13     /* F_energy = (E+p)*u */
    movsd   %xmm9, 56(%r9)
    movsd   %xmm10, 64(%r9)
    movsd   %xmm11, 72(%r9)
    movsd   %xmm12, 80(%r9)
    movsd   %xmm13, 88(%r9)

    /* Compute U_R at 96(%r9) */
    movsd   0(%rdi), %xmm0    /* rho_R */
    movsd   8(%rdi), %xmm1    /* u_R */
    movsd   16(%rdi), %xmm2   /* v_R */
    movsd   24(%rdi), %xmm3   /* w_R */
    movsd   48(%rdi), %xmm6   /* re_R */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5      /* rho*u */
    movapd  %xmm0, %xmm6
    mulsd   %xmm2, %xmm6      /* rho*v */
    movapd  %xmm0, %xmm7
    mulsd   %xmm3, %xmm7      /* rho*w */
    movapd  %xmm1, %xmm8
    mulsd   %xmm1, %xmm8
    movapd  %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm3, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    mulsd   .LC_0p5(%rip), %xmm8
    mulsd   %xmm0, %xmm8
    addsd   %xmm6, %xmm8      /* E_R */
    movsd   %xmm0, 96(%r9)
    movsd   %xmm5, 104(%r9)
    movsd   %xmm6, 112(%r9)
    movsd   %xmm7, 120(%r9)
    movsd   %xmm8, 128(%r9)

    /* Compute F_R at 136(%r9) */
    movsd   96(%r9), %xmm0    /* rho */
    movsd   104(%r9), %xmm5   /* rho*u */
    movsd   112(%r9), %xmm6   /* rho*v */
    movsd   120(%r9), %xmm7   /* rho*w */
    movsd   128(%r9), %xmm8   /* E */
    movsd   8(%rdi), %xmm1    /* u_R */
    movsd   32(%rdi), %xmm4   /* p_R */
    movapd  %xmm0, %xmm9
    mulsd   %xmm1, %xmm9
    movapd  %xmm5, %xmm10
    mulsd   %xmm1, %xmm10
    addsd   %xmm4, %xmm10
    movapd  %xmm6, %xmm11
    mulsd   %xmm1, %xmm11
    movapd  %xmm7, %xmm12
    mulsd   %xmm1, %xmm12
    movapd  %xmm8, %xmm13
    addsd   %xmm4, %xmm13
    mulsd   %xmm1, %xmm13
    movsd   %xmm9, 136(%r9)
    movsd   %xmm10, 144(%r9)
    movsd   %xmm11, 152(%r9)
    movsd   %xmm12, 160(%r9)
    movsd   %xmm13, 168(%r9)

    /* Load SL, SR */
    movsd   0(%r9), %xmm0     /* SL */
    movsd   8(%r9), %xmm1     /* SR */

    /* Check hybrid and shock */
    testq   %r12, %r12        /* hybrid */
    jz      .Lno_hybrid
    movq    (%r14,%rcx,8), %rax     /* shock[f] (cell f-1) */
    testq   %rax, %rax
    jnz     .Lhll_flux
    movq    8(%r14,%rcx,8), %rax    /* shock[f+1] (cell f) */
    testq   %rax, %rax
    jnz     .Lhll_flux
.Lno_hybrid:
    /* Upwind / HLLC */
    ucomisd %xmm0, .LC_0(%rip)   /* SL >= 0? */
    jae     .Lflux_FL            /* SL >= 0 -> F_L */
    ucomisd .LC_0(%rip), %xmm1   /* SR < 0? (0 > SR) */
    ja      .Lflux_FR            /* SR < 0 -> F_R */
    /* Else HLLC */
    jmp     .Lhllc_flux

.Lhll_flux:
    /* F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    /* Compute for 5 components using loop or unroll. Use registers for accum. */
    /* xmm0=SL, xmm1=SR. F_L at 56, F_R at 136, U_L at 16, U_R at 96. */
    movapd  %xmm1, %xmm2      /* SR */
    mulsd   %xmm0, %xmm2      /* SR*SL */
    movapd  %xmm1, %xmm3
    subsd   %xmm0, %xmm3      /* SR - SL */
    /* Component 0 (mass) */
    movsd   56(%r9), %xmm4    /* F_L_mass */
    movsd   136(%r9), %xmm5   /* F_R_mass */
    movapd  %xmm1, %xmm6
    mulsd   %xmm4, %xmm6      /* SR*F_L */
    movapd  %xmm0, %xmm7
    mulsd   %xmm5, %xmm7      /* SL*F_R */
    subsd   %xmm7, %xmm6
    movsd   96(%r9), %xmm7    /* U_R_mass */
    subsd   16(%r9), %xmm7    /* U_R - U_L */
    mulsd   %xmm2, %xmm7      /* SR*SL*(U_R-U_L) */
    addsd   %xmm7, %xmm6
    divsd   %xmm3, %xmm6
    movsd   %xmm6, 200(%r9)   /* Result mass */
    /* Component 1 (momx) */
    movsd   64(%r9), %xmm4
    movsd   144(%r9), %xmm5
    movapd  %xmm1, %xmm6
    mulsd   %xmm4, %xmm6
    movapd  %xmm0, %xmm7
    mulsd   %xmm5, %xmm7
    subsd   %xmm7, %xmm6
    movsd   104(%r9), %xmm7
    subsd   24(%r9), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    divsd   %xmm3, %xmm6
    movsd   %xmm6, 208(%r9)
    /* Component 2 (momy) */
    movsd   72(%r9), %xmm4
    movsd   152(%r9), %xmm5
    movapd  %xmm1, %xmm6
    mulsd   %xmm4, %xmm6
    movapd  %xmm0, %xmm7
    mulsd   %xmm5, %xmm7
    subsd   %xmm7, %xmm6
    movsd   112(%r9), %xmm7
    subsd   32(%r9), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    divsd   %xmm3, %xmm6
    movsd   %xmm6, 216(%r9)
    /* Component 3 (momz) */
    movsd   80(%r9), %xmm4
    movsd   160(%r9), %xmm5
    movapd  %xmm1, %xmm6
    mulsd   %xmm4, %xmm6
    movapd  %xmm0, %xmm7
    mulsd   %xmm5, %xmm7
    subsd   %xmm7, %xmm6
    movsd   120(%r9), %xmm7
    subsd   40(%r9), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    divsd   %xmm3, %xmm6
    movsd   %xmm6, 224(%r9)
    /* Component 4 (energy) */
    movsd   88(%r9), %xmm4
    movsd   168(%r9), %xmm5
    movapd  %xmm1, %xmm6
    mulsd   %xmm4, %xmm6
    movapd  %xmm0, %xmm7
    mulsd   %xmm5, %xmm7
    subsd   %xmm7, %xmm6
    movsd   128(%r9), %xmm7
    subsd   48(%r9), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    divsd   %xmm3, %xmm6
    movsd   %xmm6, 232(%r9)
    /* Load result */
    movsd   200(%r9), %xmm0
    movsd   208(%r9), %xmm1
    movsd   216(%r9), %xmm2
    movsd   224(%r9), %xmm3
    movsd   232(%r9), %xmm4
    jmp     .Lstore_flux

.Lflux_FL:
    /* F = F_L */
    movsd   56(%r9), %xmm0
    movsd   64(%r9), %xmm1
    movsd   72(%r9), %xmm2
    movsd   80(%r9), %xmm3
    movsd   88(%r9), %xmm4
    jmp     .Lstore_flux

.Lflux_FR:
    /* F = F_R */
    movsd   136(%r9), %xmm0
    movsd   144(%r9), %xmm1
    movsd   152(%r9), %xmm2
    movsd   160(%r9), %xmm3
    movsd   168(%r9), %xmm4
    jmp     .Lstore_flux

.Lhllc_flux:
    /* HLLC Implementation */
    /* lm = rho_L*(SL - u_L); rm = rho_R*(SR - u_R) */
    movsd   16(%r9), %xmm5    /* rho_L */
    movsd   8(%rsi), %xmm6    /* u_L */
    movsd   0(%r9), %xmm0     /* SL */
    movapd  %xmm0, %xmm7
    subsd   %xmm6, %xmm7      /* SL - u_L */
    mulsd   %xmm5, %xmm7      /* lm in xmm7 */

    movsd   96(%r9), %xmm5    /* rho_R */
    movsd   8(%rdi), %xmm6    /* u_R */
    movsd   8(%r9), %xmm1     /* SR */
    movapd  %xmm1, %xmm8
    subsd   %xmm6, %xmm8      /* SR - u_R */
    mulsd   %xmm5, %xmm8      /* rm in xmm8 */

    /* qs = (rm*u_R - lm*u_L + p_L - p_R) / (rm - lm) */
    movapd  %xmm8, %xmm9
    mulsd   %xmm6, %xmm9      /* rm*u_R */
    movapd  %xmm7, %xmm10
    movsd   8(%rsi), %xmm11   /* u_L */
    mulsd   %xmm11, %xmm10    /* lm*u_L */
    subsd   %xmm10, %xmm9
    movsd   32(%rsi), %xmm10  /* p_L */
    addsd   %xmm10, %xmm9
    movsd   32(%rdi), %xmm10  /* p_R */
    subsd   %xmm10, %xmm9
    movapd  %xmm8, %xmm10
    subsd   %xmm7, %xmm10     /* rm - lm */
    divsd   %xmm10, %xmm9     /* qs in xmm9 */

    /* ps = lm*(qs - u_L) + p_L */
    movapd  %xmm9, %xmm10
    subsd   %xmm11, %xmm10    /* qs - u_L */
    mulsd   %xmm7, %xmm10     /* lm*(qs-u_L) */
    addsd   32(%rsi), %xmm10  /* + p_L */
    /* ps in xmm10 */

    /* if qs >= 0: K=L, S=SL else K=R, S=SR */
    ucomisd %xmm9, .LC_0(%rip)
    jge     .Lhllc_L
    /* K=R */
    movsd   96(%r9), %xmm5    /* rho_K */
    movsd   104(%r9), %xmm6   /* rho*u_K */
    movsd   112(%r9), %xmm7   /* rho*v_K */
    movsd   120(%r9), %xmm8   /* rho*w_K */
    movsd   128(%r9), %xmm11  /* E_K */
    movsd   8(%rdi), %xmm12   /* u_K */
    movsd   32(%rdi), %xmm13  /* p_K */
    movsd   8(%r9), %xmm14    /* S = SR */
    jmp     .Lhllc_compute
.Lhllc_L:
    /* K=L */
    movsd   16(%r9), %xmm5    /* rho_L */
    movsd   24(%r9), %xmm6
    movsd   32(%r9), %xmm7
    movsd   40(%r9), %xmm8
    movsd   48(%r9), %xmm11
    movsd   8(%rsi), %xmm12   /* u_L */
    movsd   32(%rsi), %xmm13  /* p_L */
    movsd   0(%r9), %xmm14    /* S = SL */
.Lhllc_compute:
    /* nk = S - u_K */
    movapd  %xmm14, %xmm15
    subsd   %xmm12, %xmm15    /* nk */
    /* dk = S - qs */
    movapd  %xmm14, %xmm0
    subsd   %xmm9, %xmm0      /* dk */
    /* Us = (rho_K*nk/dk, rho_K*nk/dk*qs, U_K[2]*nk/dk, U_K[3]*nk/dk, (E_K*nk + ps*qs - p_K*u_K)/dk) */
    movapd  %xmm5, %xmm1      /* rho_K */
    mulsd   %xmm15, %xmm1
    divsd   %xmm0, %xmm1      /* Us_rho */
    movapd  %xmm1, %xmm2
    mulsd   %xmm9, %xmm2      /* Us_momx */
    movapd  %xmm6, %xmm3      /* rho*v_K */
    mulsd   %xmm15, %xmm3
    divsd   %xmm0, %xmm3      /* Us_momy */
    movapd  %xmm7, %xmm4      /* rho*w_K */
    mulsd   %xmm15, %xmm4
    divsd   %xmm0, %xmm4      /* Us_momz */
    /* Us_E = (E_K*nk + ps*qs - p_K*u_K)/dk */
    movapd  %xmm11, %xmm5
    mulsd   %xmm15, %xmm5
    movapd  %xmm10, %xmm6     /* ps */
    mulsd   %xmm9, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm13, %xmm6
    mulsd   %xmm12, %xmm6
    subsd   %xmm6, %xmm5
    divsd   %xmm0, %xmm5      /* Us_E */
    /* F = F_K + S*(Us - U_K) */
    /* F_K at 56 (L) or 136 (R) */
    ucomisd %xmm9, .LC_0(%rip)
    jge     .Lhllc_FL
    /* F_R at 136 */
    movsd   136(%r9), %xmm0
    movapd  %xmm1, %xmm6
    subsd   %xmm5, %xmm6      /* Us_rho - rho_K */
    mulsd   %xmm14, %xmm6
    addsd   %xmm0, %xmm6      /* F_mass */
    movsd   144(%r9), %xmm0
    movapd  %xmm2, %xmm7
    subsd   104(%r9), %xmm7
    mulsd   %xmm14, %xmm7
    addsd   %xmm0, %xmm7
    movsd   152(%r9), %xmm0
    movapd  %xmm3, %xmm8
    subsd   112(%r9), %xmm8
    mulsd   %xmm14, %xmm8
    addsd   %xmm0, %xmm8
    movsd   160(%r9), %xmm0
    movapd  %xmm4, %xmm9
    subsd   120(%r9), %xmm9
    mulsd   %xmm14, %xmm9
    addsd   %xmm0, %xmm9
    movsd   168(%r9), %xmm0
    movapd  %xmm5, %xmm10
    subsd   128(%r9), %xmm10
    mulsd   %xmm14, %xmm10
    addsd   %xmm0, %xmm10
    movsd   %xmm6, %xmm0
    movsd   %xmm7, %xmm1
    movsd   %xmm8, %xmm2
    movsd   %xmm9, %xmm3
    movsd   %xmm10, %xmm4
    jmp     .Lstore_flux
.Lhllc_FL:
    /* F_L at 56 */
    movsd   56(%r9), %xmm0
    movapd  %xmm1, %xmm6
    subsd   16(%r9), %xmm6
    mulsd   %xmm14, %xmm6
    addsd   %xmm0, %xmm6
    movsd   64(%r9), %xmm0
    movapd  %xmm2, %xmm7
    subsd   24(%r9), %xmm7
    mulsd   %xmm14, %xmm7
    addsd   %xmm0, %xmm7
    movsd   72(%r9), %xmm0
    movapd  %xmm3, %xmm8
    subsd   32(%r9), %xmm8
    mulsd   %xmm14, %xmm8
    addsd   %xmm0, %xmm8
    movsd   80(%r9), %xmm0
    movapd  %xmm4, %xmm9
    subsd   40(%r9), %xmm9
    mulsd   %xmm14, %xmm9
    addsd   %xmm0, %xmm9
    movsd   88(%r9), %xmm0
    movapd  %xmm5, %xmm10
    subsd   48(%r9), %xmm10
    mulsd   %xmm14, %xmm10
    addsd   %xmm0, %xmm10
    movsd   %xmm6, %xmm0
    movsd   %xmm7, %xmm1
    movsd   %xmm8, %xmm2
    movsd   %xmm9, %xmm3
    movsd   %xmm10, %xmm4
    jmp     .Lstore_flux

.Lriemann_zero_flux:
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3
    xorpd   %xmm4, %xmm4

.Lstore_flux:
    leaq    (%r15,%rcx,40), %rdi  /* flux + 5*f*8 */
    movsd   %xmm0, 0(%rdi)
    movsd   %xmm1, 8(%rdi)
    movsd   %xmm2, 16(%rdi)
    movsd   %xmm3, 24(%rdi)
    movsd   %xmm4, 32(%rdi)

    incq    %rcx
    jmp     .Lriemann_loop
.Lriemann_done:

    /* ============================================================
       Step 4: Artificial Viscosity
       ============================================================ */
    movsd   24(%rsp), %xmm15      /* cvisc */
    ucomisd %xmm15, .LC_0(%rip)
    je      .Lvisc_done           /* if cvisc == 0 skip */

    xorq    %rcx, %rcx            /* f = 0 */
.Lvisc_loop:
    cmpq    %rbx, %rcx
    jg      .Lvisc_done

    /* nu = cvisc * max(u_A - u_B, 0) */
    /* A = cell f-1 (q index f+2), B = cell f (q index f+3) */
    imulq   $56, %rcx, %rax
    movsd   120(%r13,%rax), %xmm0  /* u_A at q_off + 112 + 8 */
    movsd   168(%r13,%rax), %xmm1  /* u_B at q_off + 168 + 8? Wait. q_off=56*f. Cell f+2 at 56*(f+2)=56f+112. u at +8 -> 56f+120. Cell f+3 at 56f+168. u at +8 -> 56f+176. */
    /* Corrected offsets: u_A at 120(%r13,%rax), u_B at 176(%r13,%rax) */
    movsd   176(%r13,%rax), %xmm1
    subsd   %xmm1, %xmm0
    maxsd   .LC_0(%rip), %xmm0
    mulsd   %xmm15, %xmm0             /* nu in xmm0 */

    /* C_A = U_A, C_B = U_B (conserved vars) */
    /* Cell A base: q + 56*(f+2) = q + 56*rcx + 112 */
    leaq    112(%r13,%rax), %rsi   /* cell A */
    /* Cell B base: q + 56*(f+3) = q + 56*rcx + 168 */
    leaq    168(%r13,%rax), %rdi   /* cell B */

    /* Compute U_A at 0(%r9) */
    movsd   0(%rsi), %xmm1    /* rho_A */
    movsd   8(%rsi), %xmm2    /* u_A */
    movsd   16(%rsi), %xmm3   /* v_A */
    movsd   24(%rsi), %xmm4   /* w_A */
    movsd   48(%rsi), %xmm5   /* re_A */
    movapd  %xmm1, %xmm6
    mulsd   %xmm2, %xmm6      /* rho*u */
    movapd  %xmm1, %xmm7
    mulsd   %xmm3, %xmm7      /* rho*v */
    movapd  %xmm1, %xmm8
    mulsd   %xmm4, %xmm8      /* rho*w */
    movapd  %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm4, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   .LC_0p5(%rip), %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm5, %xmm9      /* E_A */
    movsd   %xmm1, 0(%r9)
    movsd   %xmm6, 8(%r9)
    movsd   %xmm7, 16(%r9)
    movsd   %xmm8, 24(%r9)
    movsd   %xmm9, 32(%r9)

    /* Compute U_B at 40(%r9) */
    movsd   0(%rdi), %xmm1    /* rho_B */
    movsd   8(%rdi), %xmm2    /* u_B */
    movsd   16(%rdi), %xmm3   /* v_B */
    movsd   24(%rdi), %xmm4   /* w_B */
    movsd   48(%rdi), %xmm5   /* re_B */
    movapd  %xmm1, %xmm6
    mulsd   %xmm2, %xmm6
    movapd  %xmm1, %xmm7
    mulsd   %xmm3, %xmm7
    movapd  %xmm1, %xmm8
    mulsd   %xmm4, %xmm8
    movapd  %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm4, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   .LC_0p5(%rip), %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm5, %xmm9
    movsd   %xmm1, 40(%r9)
    movsd   %xmm6, 48(%r9)
    movsd   %xmm7, 56(%r9)
    movsd   %xmm8, 64(%r9)
    movsd   %xmm9, 72(%r9)

    /* F += nu * (U_A - U_B) */
    /* Load current flux */
    leaq    (%r15,%rcx,40), %rdi
    movsd   0(%rdi), %xmm1    /* F_mass */
    movsd   8(%rdi), %xmm2    /* F_momx */
    movsd   16(%rdi), %xmm3   /* F_momy */
    movsd   24(%rdi), %xmm4   /* F_momz */
    movsd   32(%rdi), %xmm5   /* F_energy */

    movsd   0(%r9), %xmm6     /* U_A_mass */
    subsd   40(%r9), %xmm6    /* U_A - U_B */
    mulsd   %xmm0, %xmm6      /* nu * ... */
    addsd   %xmm6, %xmm1

    movsd   8(%r9), %xmm6
    subsd   48(%r9), %xmm6
    mulsd   %xmm0, %xmm6
    addsd   %xmm6, %xmm2

    movsd   16(%r9), %xmm6
    subsd   56(%r9), %xmm6
    mulsd   %xmm0, %xmm6
    addsd   %xmm6, %xmm3

    movsd   24(%r9), %xmm6
    subsd   64(%r9), %xmm6
    mulsd   %xmm0, %xmm6
    addsd   %xmm6, %xmm4

    movsd   32(%r9), %xmm6
    subsd   72(%r9), %xmm6
    mulsd   %xmm0, %xmm6
    addsd   %xmm6, %xmm5

    /* Store updated flux */
    movsd   %xmm1, 0(%rdi)
    movsd   %xmm2, 8(%rdi)
    movsd   %xmm3, 16(%rdi)
    movsd   %xmm4, 24(%rdi)
    movsd   %xmm5, 32(%rdi)

    incq    %rcx
    jmp     .Lvisc_loop
.Lvisc_done:

    /* Epilogue */
    /* Deallocate stack */
    leaq    2(%rbx), %rax
    imulq   $120, %rax, %rax
    addq    $192, %rax
    addq    $32, %rax
    addq    $31, %rax
    andq    $-32, %rax
    addq    $48, %rax         /* pushed regs */
    addq    %rax, %rsp

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size ni_faceflux, .-ni_faceflux
