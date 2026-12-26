/* spark_faceflux: x86-64 SysV implementation
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 */

    .text
    .globl spark_faceflux
    .type spark_faceflux,@function

/* Stack frame offsets (rsp-relative) */
.equ FR_n,        0
.equ FR_q,        8
.equ FR_shock,    16
.equ FR_hybrid,   24
.equ FR_tiny,     32
.equ FR_smalldens,40
.equ FR_smallpres,48
.equ FR_cvisc,    56
.equ FR_flux,     64
.equ FR_prevp,    72        /* 7 doubles = 56 bytes : 72..127 */
.equ FR_qm,       128       /* 7 doubles : 128..183 */
.equ FR_qp,       184       /* 7 doubles : 184..239 */
.equ FR_c,        240       /* loop var long */
.equ FR_a,        248       /* pointer scratch */
.equ FR_b,        256
.equ FR_F,        264
.equ FR_hll,      272       /* int flag (8 bytes reserved) */
.equ FR_SL,       280
.equ FR_SR,       288
.equ FR_UL,       296       /* 5 doubles : 296..335 */
.equ FR_UR,       336       /* 5 doubles : 336..375 */
.equ FR_FL,       376       /* 5 doubles : 376..415 */
.equ FR_FRv,      416       /* 5 doubles : 416..455 */
.equ FR_Ftmp,     456       /* flattening f */
.equ FR_qs,       464
.equ FR_dL,       472
.equ FR_dR,       480
.equ FR_ps,       488
.equ FR_S,        496
.equ FR_SIZE,     512

spark_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $FR_SIZE, %rsp

    movq    %rdi, FR_n(%rsp)
    movq    %rsi, FR_q(%rsp)
    movq    %rdx, FR_shock(%rsp)
    movq    %rcx, FR_hybrid(%rsp)
    movsd   %xmm0, FR_tiny(%rsp)
    movsd   %xmm1, FR_smalldens(%rsp)
    movsd   %xmm2, FR_smallpres(%rsp)
    movsd   %xmm3, FR_cvisc(%rsp)
    movq    %r8, FR_flux(%rsp)

    movq    $-1, FR_c(%rsp)

.Lloop_c:
    movq    FR_c(%rsp), %rax
    movq    FR_n(%rsp), %rbx
    cmpq    %rbx, %rax
    jg      .Lloop_c_end

    movq    %rax, %r12          /* r12 = c */

    /* ===== flattening(q, c) ===== */
    movsd   .LC_one(%rip), %xmm15   /* m */

    movq    %r12, %r13
    subq    $1, %r13            /* ii = c-1 */
    movq    %r12, %r14
    addq    $1, %r14            /* bound = c+1 */

.Lflat_loop:
    cmpq    %r14, %r13
    jg      .Lflat_done

    movq    FR_q(%rsp), %rbx
    leaq    4(%r13), %rax
    imulq   $56, %rax, %rax
    addq    %rbx, %rax
    movq    %rax, %r15           /* &Q(ii,0) */

    movsd   56+32(%r15), %xmm0
    movsd   -56+32(%r15), %xmm1
    subsd   %xmm1, %xmm0             /* dp */

    movsd   112+32(%r15), %xmm2
    movsd   -112+32(%r15), %xmm3
    subsd   %xmm3, %xmm2             /* dp2 */

    movapd  %xmm0, %xmm4
    andpd   .LC_absmask(%rip), %xmm4  /* ad */
    movapd  %xmm2, %xmm5
    andpd   .LC_absmask(%rip), %xmm5  /* ad2 */

    movsd   .LC_tinybeta(%rip), %xmm6
    maxsd   %xmm6, %xmm5
    movapd  %xmm4, %xmm6
    divsd   %xmm5, %xmm6              /* beta */

    movsd   40(%r15), %xmm7
    movsd   32(%r15), %xmm8
    mulsd   %xmm8, %xmm7
    movapd  %xmm4, %xmm8
    divsd   %xmm7, %xmm8              /* z */

    movsd   .LC_085(%rip), %xmm9
    subsd   %xmm6, %xmm9
    mulsd   .LC_inv010(%rip), %xmm9
    minsd   .LC_one(%rip), %xmm9
    maxsd   .LC_zero(%rip), %xmm9     /* f */

    movsd   56+8(%r15), %xmm10
    movsd   -56+8(%r15), %xmm11
    comisd  %xmm11, %xmm10
    jae     .Lflat_else

    movsd   .LC_075(%rip), %xmm12
    subsd   %xmm8, %xmm12
    mulsd   .LC_inv050(%rip), %xmm12
    minsd   .LC_one(%rip), %xmm12
    maxsd   .LC_zero(%rip), %xmm12    /* fz */
    maxsd   %xmm12, %xmm9
    jmp     .Lflat_after

.Lflat_else:
    movsd   .LC_one(%rip), %xmm9

.Lflat_after:
    minsd   %xmm9, %xmm15

    incq    %r13
    jmp     .Lflat_loop

.Lflat_done:
    movsd   %xmm15, FR_Ftmp(%rsp)

    /* ===== reconstruct(q, c, f, smalldens, smallpres, qm, qp) ===== */
    movq    FR_q(%rsp), %rbx
    leaq    4(%r12), %rax
    imulq   $56, %rax, %rax
    addq    %rbx, %rax
    movq    %rax, %r15           /* &Q(c,0) */

    xor     %ecx, %ecx            /* v */
.Lrecon_vloop:
    cmpl    $7, %ecx
    jge     .Lrecon_vdone

    movslq  %ecx, %rax
    leaq    (%r15,%rax,8), %rdx    /* &Q(c,v) */

    movsd   -112(%rdx), %xmm0      /* s0 */
    movsd   -56(%rdx), %xmm1       /* s1 */
    movsd   0(%rdx), %xmm2         /* s2 */
    movsd   56(%rdx), %xmm3        /* s3 */
    movsd   112(%rdx), %xmm4       /* s4 */

    /* b1: t = s0 - 2*s1 + s2, u = s0 - 4*s1 + 3*s2 */
    movapd  %xmm1, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6           /* t */
    movapd  %xmm1, %xmm7
    mulsd   .LC_four(%rip), %xmm7
    movapd  %xmm0, %xmm8
    subsd   %xmm7, %xmm8
    movapd  %xmm2, %xmm9
    mulsd   .LC_three(%rip), %xmm9
    addsd   %xmm9, %xmm8            /* u */
    mulsd   %xmm6, %xmm6
    mulsd   .LC_13_12(%rip), %xmm6
    mulsd   %xmm8, %xmm8
    mulsd   .LC_quarter(%rip), %xmm8
    addsd   %xmm8, %xmm6            /* b1 */

    /* b2: t = s1-2*s2+s3, u = s1-s3 */
    movapd  %xmm2, %xmm9
    addsd   %xmm9, %xmm9
    movapd  %xmm1, %xmm10
    subsd   %xmm9, %xmm10
    addsd   %xmm3, %xmm10           /* t */
    movapd  %xmm1, %xmm11
    subsd   %xmm3, %xmm11           /* u */
    mulsd   %xmm10, %xmm10
    mulsd   .LC_13_12(%rip), %xmm10
    mulsd   %xmm11, %xmm11
    mulsd   .LC_quarter(%rip), %xmm11
    addsd   %xmm11, %xmm10          /* b2 */

    /* b3: t = s2-2*s3+s4, u = 3*s2-4*s3+s4 */
    movapd  %xmm3, %xmm12
    addsd   %xmm12, %xmm12
    movapd  %xmm2, %xmm13
    subsd   %xmm12, %xmm13
    addsd   %xmm4, %xmm13           /* t */
    movapd  %xmm2, %xmm14
    mulsd   .LC_three(%rip), %xmm14
    movapd  %xmm3, %xmm12
    mulsd   .LC_four(%rip), %xmm12
    subsd   %xmm12, %xmm14
    addsd   %xmm4, %xmm14            /* u */
    mulsd   %xmm13, %xmm13
    mulsd   .LC_13_12(%rip), %xmm13
    mulsd   %xmm14, %xmm14
    mulsd   .LC_quarter(%rip), %xmm14
    addsd   %xmm14, %xmm13           /* b3 */

    /* tau = |b1-b3| */
    movapd  %xmm6, %xmm14
    subsd   %xmm13, %xmm14
    andpd   .LC_absmask(%rip), %xmm14  /* tau */

    movapd  %xmm6, %xmm9
    addsd   .LC_eps36(%rip), %xmm9
    movapd  %xmm14, %xmm11
    divsd   %xmm9, %xmm11
    addsd   .LC_one(%rip), %xmm11
    movapd  %xmm11, %xmm6            /* b1 final */

    movapd  %xmm10, %xmm9
    addsd   .LC_eps36(%rip), %xmm9
    movapd  %xmm14, %xmm11
    divsd   %xmm9, %xmm11
    addsd   .LC_one(%rip), %xmm11
    movapd  %xmm11, %xmm10           /* b2 final */

    movapd  %xmm13, %xmm9
    addsd   .LC_eps36(%rip), %xmm9
    movapd  %xmm14, %xmm11
    divsd   %xmm9, %xmm11
    addsd   .LC_one(%rip), %xmm11
    movapd  %xmm11, %xmm13           /* b3 final */

    /* save s0..s4 and b1,b2,b3 to stack to free registers */
    movsd   %xmm0, -256(%rsp)   /* s0 */
    movsd   %xmm1, -248(%rsp)   /* s1 */
    movsd   %xmm2, -240(%rsp)   /* s2 */
    movsd   %xmm3, -232(%rsp)   /* s3 */
    movsd   %xmm4, -224(%rsp)   /* s4 */
    movsd   %xmm6, -216(%rsp)   /* b1 */
    movsd   %xmm10,-208(%rsp)   /* b2 */
    movsd   %xmm13,-200(%rsp)   /* b3 */

    /* ---- up ---- */
    movsd   -216(%rsp), %xmm9
    mulsd   .LC_0_1(%rip), %xmm9     /* a1 */
    movsd   -208(%rsp), %xmm11
    mulsd   .LC_0_6(%rip), %xmm11    /* a2 */
    movsd   -200(%rsp), %xmm12
    mulsd   .LC_0_3(%rip), %xmm12    /* a3 */
    movsd   %xmm9, -192(%rsp)
    movsd   %xmm11,-184(%rsp)
    movsd   %xmm12,-176(%rsp)

    movapd  %xmm9, %xmm14
    addsd   %xmm11, %xmm14
    addsd   %xmm12, %xmm14
    movsd   .LC_one(%rip), %xmm8
    divsd   %xmm14, %xmm8            /* inv */
    movsd   %xmm8, -168(%rsp)

    /* poly1 = 2/6*s0 -7/6*s1 +11/6*s2 */
    movsd   -256(%rsp), %xmm14
    mulsd   .LC_p1_0(%rip), %xmm14
    movsd   -248(%rsp), %xmm5
    mulsd   .LC_p1_1(%rip), %xmm5
    addsd   %xmm5, %xmm14
    movsd   -240(%rsp), %xmm5
    mulsd   .LC_p1_2(%rip), %xmm5
    addsd   %xmm5, %xmm14            /* poly1 */
    mulsd   -192(%rsp), %xmm14       /* a1*poly1 */
    mulsd   -168(%rsp), %xmm14       /* inv*a1*poly1 */

    /* poly2 = -1/6*s1 + 5/6*s2 + 2/6*s3 */
    movsd   -248(%rsp), %xmm5
    mulsd   .LC_p2_1(%rip), %xmm5
    movsd   -240(%rsp), %xmm9
    mulsd   .LC_p2_2(%rip), %xmm9
    addsd   %xmm9, %xmm5
    movsd   -232(%rsp), %xmm9
    mulsd   .LC_p2_3(%rip), %xmm9
    addsd   %xmm9, %xmm5              /* poly2 */
    mulsd   -184(%rsp), %xmm5         /* a2*poly2 */
    mulsd   -168(%rsp), %xmm5
    addsd   %xmm5, %xmm14

    /* poly3 = 2/6*s2 + 5/6*s3 -1/6*s4 */
    movsd   -240(%rsp), %xmm5
    mulsd   .LC_p3_2(%rip), %xmm5
    movsd   -232(%rsp), %xmm9
    mulsd   .LC_p3_3(%rip), %xmm9
    addsd   %xmm9, %xmm5
    movsd   -224(%rsp), %xmm9
    mulsd   .LC_p3_4(%rip), %xmm9
    addsd   %xmm9, %xmm5               /* poly3 */
    mulsd   -176(%rsp), %xmm5          /* a3*poly3 */
    mulsd   -168(%rsp), %xmm5
    addsd   %xmm5, %xmm14               /* up raw */

    /* up = f*up + (1-f)*s2 */
    movsd   FR_Ftmp(%rsp), %xmm15
    movapd  %xmm14, %xmm9
    mulsd   %xmm15, %xmm9
    movsd   .LC_one(%rip), %xmm5
    subsd   %xmm15, %xmm5
    movsd   -240(%rsp), %xmm11
    mulsd   %xmm5, %xmm11
    addsd   %xmm11, %xmm9
    movapd  %xmm9, %xmm14             /* up final */
    movsd   %xmm14, -160(%rsp)        /* store up */

    /* ---- um ---- */
    movsd   -216(%rsp), %xmm9
    mulsd   .LC_0_3(%rip), %xmm9     /* a1 = 0.3*b1 */
    movsd   -208(%rsp), %xmm11
    mulsd   .LC_0_6(%rip), %xmm11    /* a2 = 0.6*b2 */
    movsd   -200(%rsp), %xmm12
    mulsd   .LC_0_1(%rip), %xmm12    /* a3 = 0.1*b3 */
    movsd   %xmm9, -192(%rsp)
    movsd   %xmm11,-184(%rsp)
    movsd   %xmm12,-176(%rsp)

    movapd  %xmm9, %xmm5
    addsd   %xmm11, %xmm5
    addsd   %xmm12, %xmm5
    movsd   .LC_one(%rip), %xmm8
    divsd   %xmm5, %xmm8              /* inv */
    movsd   %xmm8, -168(%rsp)

    /* poly1 = -1/6*s0 + 5/6*s1 + 2/6*s2 */
    movsd   -256(%rsp), %xmm5
    mulsd   .LC_m1_0(%rip), %xmm5
    movsd   -248(%rsp), %xmm9
    mulsd   .LC_m1_1(%rip), %xmm9
    addsd   %xmm9, %xmm5
    movsd   -240(%rsp), %xmm9
    mulsd   .LC_m1_2(%rip), %xmm9
    addsd   %xmm9, %xmm5             /* poly1 */
    mulsd   -192(%rsp), %xmm5         /* a1*poly1 */
    mulsd   -168(%rsp), %xmm5

    /* poly2 = 2/6*s1 + 5/6*s2 -1/6*s3 */
    movsd   -248(%rsp), %xmm9
    mulsd   .LC_m2_1(%rip), %xmm9
    movsd   -240(%rsp), %xmm11
    mulsd   .LC_m2_2(%rip), %xmm11
    addsd   %xmm11, %xmm9
    movsd   -232(%rsp), %xmm11
    mulsd   .LC_m2_3(%rip), %xmm11
    addsd   %xmm11, %xmm9              /* poly2 */
    mulsd   -184(%rsp), %xmm9          /* a2*poly2 */
    mulsd   -168(%rsp), %xmm9
    addsd   %xmm9, %xmm5

    /* poly3 = 11/6*s2 -7/6*s3 + 2/6*s4 */
    movsd   -240(%rsp), %xmm9
    mulsd   .LC_m3_2(%rip), %xmm9
    movsd   -232(%rsp), %xmm11
    mulsd   .LC_m3_3(%rip), %xmm11
    addsd   %xmm11, %xmm9
    movsd   -224(%rsp), %xmm11
    mulsd   .LC_m3_4(%rip), %xmm11
    addsd   %xmm11, %xmm9              /* poly3 */
    mulsd   -176(%rsp), %xmm9
    mulsd   -168(%rsp), %xmm9
    addsd   %xmm9, %xmm5                /* um raw */

    /* um = f*um + (1-f)*s2 */
    movsd   FR_Ftmp(%rsp), %xmm15
    movapd  %xmm5, %xmm9
    mulsd   %xmm15, %xmm9
    movsd   .LC_one(%rip), %xmm11
    subsd   %xmm15, %xmm11
    movsd   -240(%rsp), %xmm12
    mulsd   %xmm11, %xmm12
    addsd   %xmm12, %xmm9
    movapd  %xmm9, %xmm5                /* um final */

    /* reload up, s2 */
    movsd   -160(%rsp), %xmm14          /* up */
    movsd   -240(%rsp), %xmm2           /* s2 */

    /* if (up - s2)*(s2 - um) <= 0 -> up = s2, um = s2 */
    movapd  %xmm14, %xmm9
    subsd   %xmm2, %xmm9           /* up - s2 */
    movapd  %xmm2, %xmm11
    subsd   %xmm5, %xmm11          /* s2 - um */
    mulsd   %xmm11, %xmm9
    xorpd   %xmm12, %xmm12
    comisd  %xmm9, %xmm12          /* compare 0 vs product */
    jb      .Lrecon_nomono
    movapd  %xmm2, %xmm14
    movapd  %xmm2, %xmm5
.Lrecon_nomono:

    movslq  %ecx, %rax
    leaq    FR_qp(%rsp), %r8
    movsd   %xmm14, (%r8,%rax,8)
    leaq    FR_qm(%rsp), %r8
    movsd   %xmm5, (%r8,%rax,8)

    incl    %ecx
    jmp     .Lrecon_vloop

.Lrecon_vdone:
    movsd   FR_smalldens(%rsp), %xmm0
    movsd   FR_qp+0(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, FR_qp+0(%rsp)
    movsd   FR_qm+0(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, FR_qm+0(%rsp)

    movsd   FR_smallpres(%rsp), %xmm0
    movsd   FR_qp+32(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, FR_qp+32(%rsp)
    movsd   FR_qm+32(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, FR_qm+32(%rsp)

    /* ===== if c >= 0: riemann + viscosity ===== */
    movq    %r12, %rax
    testq   %rax, %rax
    jl      .Lskip_face

    movq    FR_q(%rsp), %rbx
    leaq    3(%r12), %rax
    imulq   $56, %rax, %rax
    addq    %rbx, %rax
    movq    %rax, FR_a(%rsp)

    leaq    4(%r12), %rax
    imulq   $56, %rax, %rax
    addq    %rbx, %rax
    movq    %rax, FR_b(%rsp)

    movq    FR_flux(%rsp), %rax
    movq    %r12, %rcx
    imulq   $40, %rcx, %rcx
    addq    %rcx, %rax
    movq    %rax, FR_F(%rsp)

    /* hll flag = hybrid && (shock[c] || shock[c+1]) */
    xorl    %eax, %eax
    movq    FR_hybrid(%rsp), %rbx
    testq   %rbx, %rbx
    jz      .Lhll_zero
    movq    FR_shock(%rsp), %rbx
    movq    %r12, %rcx
    addq    $1, %rcx
    movq    (%rbx,%rcx,8), %rdx
    movq    %r12, %rcx
    addq    $2, %rcx
    movq    (%rbx,%rcx,8), %rsi
    orq     %rsi, %rdx
    testq   %rdx, %rdx
    setnz   %al
.Lhll_zero:
    movl    %eax, FR_hll(%rsp)

    /* ---- riemann(prevp, qm, hll, tiny, F) ---- */
    leaq    FR_prevp(%rsp), %r9     /* L */
    leaq    FR_qm(%rsp), %r10       /* R */

    movsd   0(%r9), %xmm0           /* rL */
    movsd   8(%r9), %xmm1           /* uL */
    movsd   32(%r9), %xmm2          /* pL */
    movsd   0(%r10), %xmm3          /* rR */
    movsd   8(%r10), %xmm4          /* uR */
    movsd   32(%r10), %xmm5         /* pR */

    movsd   FR_tiny(%rsp), %xmm6
    xorpd   %xmm7, %xmm7
    xorl    %r8d, %r8d

    comisd  %xmm6, %xmm0
    jae     .Lchk2
    comisd  %xmm7, %xmm0
    jbe     .Lchk2
    movl    $1, %r8d
.Lchk2:
    comisd  %xmm6, %xmm3
    jae     .Lchk3
    comisd  %xmm7, %xmm3
    jbe     .Lchk3
    movl    $1, %r8d
.Lchk3:
    comisd  %xmm6, %xmm2
    jae     .Lchk4
    comisd  %xmm7, %xmm2
    jbe     .Lchk4
    movl    $1, %r8d
.Lchk4:
    comisd  %xmm6, %xmm5
    jae     .Lchk_done
    comisd  %xmm7, %xmm5
    jbe     .Lchk_done
    movl    $1, %r8d
.Lchk_done:
    testl   %r8d, %r8d
    jz      .Lriemann_normal

    xorpd   %xmm0, %xmm0
    movq    FR_F(%rsp), %r11
    movsd   %xmm0, 0(%r11)
    movsd   %xmm0, 8(%r11)
    movsd   %xmm0, 16(%r11)
    movsd   %xmm0, 24(%r11)
    movsd   %xmm0, 32(%r11)
    jmp     .Lriemann_done

.Lriemann_normal:
    leaq    FR_prevp(%rsp), %r9
    leaq    FR_qm(%rsp), %r10

    movsd   0(%r9), %xmm0           /* rL */
    movsd   8(%r9), %xmm1           /* uL */
    movsd   32(%r9), %xmm2          /* pL */
    movsd   0(%r10), %xmm3          /* rR */
    movsd   8(%r10), %xmm4          /* uR */
    movsd   32(%r10), %xmm5         /* pR */
    movsd   40(%r9), %xmm8           /* gamcL */
    movsd   40(%r10), %xmm9          /* gamcR */

    movapd  %xmm8, %xmm10
    mulsd   %xmm2, %xmm10
    divsd   %xmm0, %xmm10
    sqrtsd  %xmm10, %xmm10           /* cL */
    movapd  %xmm9, %xmm11
    mulsd   %xmm5, %xmm11
    divsd   %xmm3, %xmm11
    sqrtsd  %xmm11, %xmm11           /* cR */

    movapd  %xmm1, %xmm12
    subsd   %xmm10, %xmm12          /* uL-cL */
    movapd  %xmm4, %xmm13
    subsd   %xmm11, %xmm13          /* uR-cR */
    movapd  %xmm12, %xmm14
    minsd   %xmm13, %xmm14          /* SL */

    movapd  %xmm1, %xmm12
    addsd   %xmm10, %xmm12          /* uL+cL */
    movapd  %xmm4, %xmm13
    addsd   %xmm11, %xmm13          /* uR+cR */
    movapd  %xmm12, %xmm15
    maxsd   %xmm13, %xmm15          /* SR */

    movsd   %xmm14, FR_SL(%rsp)
    movsd   %xmm15, FR_SR(%rsp)

    movsd   16(%r9), %xmm6           /* vyL */
    movsd   24(%r9), %xmm7           /* vzL */
    movsd   16(%r10), %xmm8          /* vyR */
    movsd   24(%r10), %xmm9          /* vzR */

    movapd  %xmm1, %xmm10
    mulsd   %xmm1, %xmm10
    movapd  %xmm6, %xmm12
    mulsd   %xmm6, %xmm12
    addsd   %xmm12, %xmm10
    movapd  %xmm7, %xmm12
    mulsd   %xmm7, %xmm12
    addsd   %xmm12, %xmm10          /* u2L */

    movapd  %xmm4, %xmm11
    mulsd   %xmm4, %xmm11
    movapd  %xmm8, %xmm12
    mulsd   %xmm8, %xmm12
    addsd   %xmm12, %xmm11
    movapd  %xmm9, %xmm12
    mulsd   %xmm9, %xmm12
    addsd   %xmm12, %xmm11          /* u2R */

    movsd   48(%r9), %xmm13          /* rhoeL */
    movsd   48(%r10), %xmm14x        /* placeholder replaced below */

    movsd   48(%r10), %xmm0b_unused
    /* store u2L,u2R,rhoeL,rhoeR,vyL,vzL,vyR,vzR to stack for later use */
    movsd   %xmm10, -256(%rsp)   /* u2L */
    movsd   %xmm11, -248(%rsp)   /* u2R */
    movsd   %xmm13, -240(%rsp)   /* rhoeL */
    movsd   48(%r10), %xmm13
    movsd   %xmm13, -232(%rsp)   /* rhoeR */
    movsd   %xmm6, -224(%rsp)    /* vyL */
    movsd   %xmm7, -216(%rsp)    /* vzL */
    movsd   %xmm8, -208(%rsp)    /* vyR */
    movsd   %xmm9, -200(%rsp)    /* vzR */

    /* UL[0]=rL,UL[1]=rL*uL,UL[2]=rL*vyL,UL[3]=rL*vzL,UL[4]=0.5*rL*u2L+rhoeL */
    movsd   %xmm0, FR_UL+0(%rsp)
    movapd  %xmm0, %xmm12
    mulsd   %xmm1, %xmm12
    movsd   %xmm12, FR_UL+8(%rsp)
    movapd  %xmm0, %xmm12
    mulsd   -224(%rsp), %xmm12
    movsd   %xmm12, FR_UL+16(%rsp)
    movapd  %xmm0, %xmm12
    mulsd   -216(%rsp), %xmm12
    movsd   %xmm12, FR_UL+24(%rsp)
    movapd  %xmm0, %xmm12
    mulsd   -256(%rsp), %xmm12
    mulsd   .LC_half(%rip), %xmm12
    addsd   -240(%rsp), %xmm12
    movsd   %xmm12, FR_UL+32(%rsp)

    movsd   %xmm3, FR_UR+0(%rsp)
    movapd  %xmm3, %xmm12
    mulsd   %xmm4, %xmm12
    movsd   %xmm12, FR_UR+8(%rsp)
    movapd  %xmm3, %xmm12
    mulsd   -208(%rsp), %xmm12
    movsd   %xmm12, FR_UR+16(%rsp)
    movapd  %xmm3, %xmm12
    mulsd   -200(%rsp), %xmm12
    movsd   %xmm12, FR_UR+24(%rsp)
    movapd  %xmm3, %xmm12
    mulsd   -248(%rsp), %xmm12
    mulsd   .LC_half(%rip), %xmm12
    addsd   -232(%rsp), %xmm12
    movsd   %xmm12, FR_UR+32(%rsp)

    /* FL[0]=rL*uL; FL[1]=FL0*uL+pL; FL[2]=FL0*vyL; FL[3]=FL0*vzL; FL[4]=(UL4+pL)*uL */
    movsd   FR_UL+8(%rsp), %xmm12
    movsd   %xmm12, FR_FL+0(%rsp)
    movapd  %xmm12, %xmm15x
    movapd  %xmm12, %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm2, %xmm9
    movsd   %xmm9, FR_FL+8(%rsp)
    movapd  %xmm12, %xmm9
    mulsd   -224(%rsp), %xmm9
    movsd   %xmm9, FR_FL+16(%rsp)
    movapd  %xmm12, %xmm9
    mulsd   -216(%rsp), %xmm9
    movsd   %xmm9, FR_FL+24(%rsp)
    movsd   FR_UL+32(%rsp), %xmm9
    addsd   %xmm2, %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, FR_FL+32(%rsp)

    movsd   FR_UR+8(%rsp), %xmm12
    movsd   %xmm12, FR_FRv+0(%rsp)
    movapd  %xmm12, %xmm9
    mulsd   %xmm4, %xmm9
    addsd   %xmm5, %xmm9
    movsd   %xmm9, FR_FRv+8(%rsp)
    movapd  %xmm12, %xmm9
    mulsd   -208(%rsp), %xmm9
    movsd   %xmm9, FR_FRv+16(%rsp)
    movapd  %xmm12, %xmm9
    mulsd   -200(%rsp), %xmm9
    movsd   %xmm9, FR_FRv+24(%rsp)
    movsd   FR_UR+32(%rsp), %xmm9
    addsd   %xmm5, %xmm9
    mulsd   %xmm4, %xmm9
    movsd   %xmm9, FR_FRv+32(%rsp)

    movsd   FR_SL(%rsp), %xmm14
    movsd   FR_SR(%rsp), %xmm15

    movl    FR_hll(%rsp), %eax
    testl   %eax, %eax
    jz      .Lriemann_exact

    /* HLL branch */
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm14
    jbe     .Lhll_chk_SR
    movq    FR_F(%rsp), %r11
    movsd   FR_FL+0(%rsp), %xmm0
    movsd   %xmm0, 0(%r11)
    movsd   FR_FL+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   FR_FL+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   FR_FL+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   FR_FL+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     .Lriemann_done

.Lhll_chk_SR:
    xorpd   %xmm0, %xmm0
    comisd  %xmm15, %xmm0
    jbe     .Lhll_mid
    movq    FR_F(%rsp), %r11
    movsd   FR_FRv+0(%rsp), %xmm0
    movsd   %xmm0, 0(%r11)
    movsd   FR_FRv+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   FR_FRv+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   FR_FRv+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   FR_FRv+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     .Lriemann_done

.Lhll_mid:
    movapd  %xmm15, %xmm1
    subsd   %xmm14, %xmm1           /* SR-SL */
    movapd  %xmm15, %xmm2
    mulsd   %xmm14, %xmm2           /* SR*SL */
    movq    FR_F(%rsp), %r11
    xorl    %ecx, %ecx
.Lhll_vloop:
    cmpl    $5, %ecx
    jge     .Lriemann_done
    movslq  %ecx, %rax
    movsd   FR_FL(%rsp,%rax,8), %xmm3
    mulsd   %xmm15, %xmm3
    movsd   FR_FRv(%rsp,%rax,8), %xmm4
    mulsd   %xmm14, %xmm4
    subsd   %xmm4, %xmm3
    movsd   FR_UR(%rsp,%rax,8), %xmm5
    movsd   FR_UL(%rsp,%rax,8), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, (%r11,%rax,8)
    incl    %ecx
    jmp     .Lhll_vloop

.Lriemann_exact:
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm14
    jb      .Lexact_cont
    movq    FR_F(%rsp), %r11
    movsd   FR_FL+0(%rsp), %xmm0
    movsd   %xmm0, 0(%r11)
    movsd   FR_FL+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   FR_FL+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   FR_FL+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   FR_FL+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     .Lriemann_done

.Lexact_cont:
    leaq    FR_prevp(%rsp), %r9
    leaq    FR_qm(%rsp), %r10
    movsd   0(%r9), %xmm0            /* rL */
    movsd   8(%r9), %xmm1            /* uL */
    movsd   32(%r9), %xmm2           /* pL */
    movsd   0(%r10), %xmm3           /* rR */
    movsd   8(%r10), %xmm4           /* uR */
    movsd   32(%r10), %xmm5          /* pR */
    /* SL in xmm14, SR in xmm15 */

    movapd  %xmm15, %xmm6
    subsd   %xmm4, %xmm6             /* SR-uR = nR */
    movapd  %xmm3, %xmm7
    mulsd   %xmm4, %xmm7
    mulsd   %xmm6, %xmm7              /* rR*uR*nR */

    movapd  %xmm14, %xmm8
    subsd   %xmm1, %xmm8              /* SL-uL = nL */
    movapd  %xmm0, %xmm9
    mulsd   %xmm1, %xmm9
    mulsd   %xmm8, %xmm9               /* rL*uL*nL */

    movapd  %xmm7, %xmm10
    subsd   %xmm9, %xmm10
    addsd   %xmm2, %xmm10
    subsd   %xmm5, %xmm10              /* numerator */

    movapd  %xmm3, %xmm11
    mulsd   %xmm6, %xmm11               /* rR*nR */
    movapd  %xmm0, %xmm12
    mulsd   %xmm8, %xmm12               /* rL*nL */
    movapd  %xmm11, %xmm13
    subsd   %xmm12, %xmm13              /* denominator */

    movapd  %xmm10, %xmm1x
    divsd   %xmm13, %xmm1x               /* qs */
    movsd   %xmm1x, FR_qs(%rsp)

    movapd  %xmm14, %xmm2x
    subsd   %xmm1x, %xmm2x               /* dL = SL-qs */
    movsd   %xmm2x, FR_dL(%rsp)
    movapd  %xmm15, %xmm3x
    subsd   %xmm1x, %xmm3x               /* dR = SR-qs */
    movsd   %xmm3x, FR_dR(%rsp)

    /* ps = rL*nL*(qs-uL) + pL */
    movapd  %xmm1x, %xmm4x
    subsd   %xmm1, %xmm4x                /* qs-uL */
    movapd  %xmm0, %xmm5x
    mulsd   %xmm8, %xmm5x                 /* rL*nL */
    mulsd   %xmm4x, %xmm5x                /* rL*nL*(qs-uL) */
    addsd   %xmm2, %xmm5x
    movsd   %xmm5x, FR_ps(%rsp)           /* ps */

    /* also stash nL (xmm8) and nR (xmm6) to stack */
    movsd   %xmm8, -256(%rsp)   /* nL */
    movsd   %xmm6, -248(%rsp)   /* nR */

    xorpd   %xmm7x, %xmm7x
    comisd  %xmm7x, %xmm1x
    jb      .Lexact_qsneg

    /* qs >= 0: S=SL, ratio = nL/dL */
    movsd   -256(%rsp), %xmm9x
    divsd   FR_dL(%rsp), %xmm9x           /* nL/dL */

    movsd   FR_UL+0(%rsp), %xmm10x
    mulsd   %xmm9x, %xmm10x               /* US0 */
    movapd  %xmm10x, %xmm11x              /* US0 */
    movapd  %xmm11x, %xmm12x
    mulsd   FR_qs(%rsp), %xmm12x           /* US1 = US0*qs */
    movsd   FR_UL+16(%rsp), %xmm13x
    mulsd   %xmm9x, %xmm13x                /* US2 */
    movsd   FR_UL+24(%rsp), %xmm14x2
    mulsd   %xmm9x, %xmm14x2                /* US3 */
    movsd   FR_UL+32(%rsp), %xmm15x2
    mulsd   %xmm9x, %xmm15x2                /* UL4*nL/dL */
    movsd   FR_ps(%rsp), %xmm0x2
    mulsd   FR_qs(%rsp), %xmm0x2             /* ps*qs */
    movapd  %xmm2, %xmm1x2
    mulsd   %xmm1, %xmm1x2                  /* pL*uL */
    subsd   %xmm1x2, %xmm0x2                 /* ps*qs - pL*uL */
    divsd   FR_dL(%rsp), %xmm0x2              /* / dL */
    addsd   %xmm0x2, %xmm15x2                  /* US4 */

    movsd   FR_SL(%rsp), %xmm3x2              /* S */

    movq    FR_F(%rsp), %r11

    movsd   FR_FL+0(%rsp), %xmm4x
    movsd   FR_UL+0(%rsp), %xmm5x2
    movapd  %xmm11x, %xmm6x
    subsd   %xmm5x2, %xmm6x
    mulsd   %xmm3x2, %xmm6x
    addsd   %xmm6x, %xmm4x
    movsd   %xmm4x, 0(%r11)

    movsd   FR_FL+8(%rsp), %xmm4x
    movsd   FR_UL+8(%rsp), %xmm5x2
    movapd  %xmm12x, %xmm6x
    subsd   %xmm5x2, %xmm6x
    mulsd   %xmm3x2, %xmm6x
    addsd   %xmm6x, %xmm4x
    movsd   %xmm4x, 8(%r11)

    movsd   FR_FL+16(%rsp), %xmm4x
    movsd   FR_UL+16(%rsp), %xmm5x2
    movapd  %xmm13x, %xmm6x
    subsd   %xmm5x2, %xmm6x
    mulsd   %xmm3x2, %xmm6x
    addsd   %xmm6x, %xmm4x
    movsd   %xmm4x, 16(%r11)

    movsd   FR_FL+24(%rsp), %xmm4x
    movsd   FR_UL+24(%rsp), %xmm5x2
    movapd  %xmm14x2, %xmm6x
    subsd   %xmm5x2, %xmm6x
    mulsd   %xmm3x2, %xmm6x
    addsd   %xmm6x, %xmm4x
    movsd   %xmm4x, 24(%r11)

    movsd   FR_FL+32(%rsp), %xmm4x
    movsd   FR_UL+32(%rsp), %xmm5x2
    movapd  %xmm15x2, %xmm6x
    subsd   %xmm5x2, %xmm6x
    mulsd   %xmm3x2, %xmm6x
    addsd   %xmm6x, %xmm4x
    movsd   %xmm4x, 32(%r11)

    jmp     .Lriemann_done

.Lexact_qsneg:
    xorpd   %xmm7y, %xmm7y
    comisd  %xmm7y, %xmm15
    jb      .Lexact_FR_only

    movsd   -248(%rsp), %xmm9y           /* nR */
    divsd   FR_dR(%rsp), %xmm9y           /* nR/dR */

    movsd   FR_UR+0(%rsp), %xmm10y
    mulsd   %xmm9y, %xmm10y
    movapd  %xmm10y, %xmm11y
    movapd  %xmm11y, %xmm12y
    mulsd   FR_qs(%rsp), %xmm12y
    movsd   FR_UR+16(%rsp), %xmm13y
    mulsd   %xmm9y, %xmm13y
    movsd   FR_UR+24(%rsp), %xmm14y
    mulsd   %xmm9y, %xmm14y
    movsd   FR_UR+32(%rsp), %xmm15y
    mulsd   %xmm9y, %xmm15y
    movsd   FR_ps(%rsp), %xmm0y
    mulsd   FR_qs(%rsp), %xmm0y
    movapd  %xmm5, %xmm1y
    mulsd   %xmm4, %xmm1y
    subsd   %xmm1y, %xmm0y
    divsd   FR_dR(%rsp), %xmm0y
    addsd   %xmm0y, %xmm15y

    movsd   FR_SR(%rsp), %xmm3y

    movq    FR_F(%rsp), %r11

    movsd   FR_FRv+0(%rsp), %xmm4z
    movsd   FR_UR+0(%rsp), %xmm5z
    movapd  %xmm11y, %xmm6z
    subsd   %xmm5z, %xmm6z
    mulsd   %xmm3y, %xmm6z
    addsd   %xmm6z, %xmm4z
    movsd   %xmm4z, 0(%r11)

    movsd   FR_FRv+8(%rsp), %xmm4z
    movsd   FR_UR+8(%rsp), %xmm5z
    movapd  %xmm12y, %xmm6z
    subsd   %xmm5z, %xmm6z
    mulsd   %xmm3y, %xmm6z
    addsd   %xmm6z, %xmm4z
    movsd   %xmm4z, 8(%r11)

    movsd   FR_FRv+16(%rsp), %xmm4z
    movsd   FR_UR+16(%rsp), %xmm5z
    movapd  %xmm13y, %xmm6z
    subsd   %xmm5z, %xmm6z
    mulsd   %xmm3y, %xmm6z
    addsd   %xmm6z, %xmm4z
    movsd   %xmm4z, 16(%r11)

    movsd   FR_FRv+24(%rsp), %xmm4z
    movsd   FR_UR+24(%rsp), %xmm5z
    movapd  %xmm14y, %xmm6z
    subsd   %xmm5z, %xmm6z
    mulsd   %xmm3y, %xmm6z
    addsd   %xmm6z, %xmm4z
    movsd   %xmm4z, 24(%r11)

    movsd   FR_FRv+32(%rsp), %xmm4z
    movsd   FR_UR+32(%rsp), %xmm5z
    movapd  %xmm15y, %xmm6z
    subsd   %xmm5z, %xmm6z
    mulsd   %xmm3y, %xmm6z
    addsd   %xmm6z, %xmm4z
    movsd   %xmm4z, 32(%r11)

    jmp     .Lriemann_done

.Lexact_FR_only:
    movq    FR_F(%rsp), %r11
    movsd   FR_FRv+0(%rsp), %xmm0
    movsd   %xmm0, 0(%r11)
    movsd   FR_FRv+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   FR_FRv+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   FR_FRv+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   FR_FRv+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)

.Lriemann_done:

    /* ---- viscosity correction ---- */
    movq    FR_a(%rsp), %rax
    movq    FR_b(%rsp), %rbx
    movq    FR_F(%rsp), %r11

    movsd   8(%rax), %xmm0         /* a.VELX */
    movsd   8(%rbx), %xmm1         /* b.VELX */
    movapd  %xmm1, %xmm2
    subsd   %xmm0, %xmm2            /* b.VELX - a.VELX */
    xorpd   %xmm3, %xmm3
    subsd   %xmm2, %xmm3            /* d = -(b.VELX - a.VELX) */
    maxsd   .LC_zero(%rip), %xmm3   /* max(d,0) */
    movsd   FR_cvisc(%rsp), %xmm4
    mulsd   %xmm4, %xmm3            /* avisc */

    /* ea */
    movsd   0(%rax), %xmm5          /* a.DENS */
    movsd   8(%rax), %xmm6          /* a.VELX */
    movsd   16(%rax), %xmm7         /* a.VELY */
    movsd   24(%rax), %xmm8         /* a.VELZ */
    movapd  %xmm6, %xmm9
    mulsd   %xmm6, %xmm9
    movapd  %xmm7, %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm8, %xmm10
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm5, %xmm9
    mulsd   .LC_half(%rip), %xmm9
    movsd   48(%rax), %xmm10
    addsd   %xmm10, %xmm9             /* ea */
    movsd   %xmm9, FR_qs(%rsp)        /* stash ea */

    /* eb */
    movsd   0(%rbx), %xmm5
    movsd   8(%rbx), %xmm6
    movsd   16(%rbx), %xmm7
    movsd   24(%rbx), %xmm8
    movapd  %xmm6, %xmm9
    mulsd   %xmm6, %xmm9
    movapd  %xmm7, %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm8, %xmm10
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm5, %xmm9
    mulsd   .LC_half(%rip), %xmm9
    movsd   48(%rbx), %xmm10
    addsd   %xmm10, %xmm9             /* eb */
    movsd   %xmm9, FR_dL(%rsp)        /* stash eb */

    /* F[0] += avisc*(a.DENS - b.DENS) */
    movsd   0(%rax), %xmm5
    movsd   0(%rbx), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   0(%r11), %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, 0(%r11)

    /* F[1] += avisc*(a.DENS*a.VELX - b.DENS*b.VELX) */
    movsd   0(%rax), %xmm5
    movsd   8(%rax), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   0(%rbx), %xmm8
    movsd   8(%rbx), %xmm9
    mulsd   %xmm9, %xmm8
    subsd   %xmm8, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   8(%r11), %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, 8(%r11)

    /* F[2] += avisc*(a.DENS*a.VELY - b.DENS*b.VELY) */
    movsd   0(%rax), %xmm5
    movsd   16(%rax), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   0(%rbx), %xmm8
    movsd   16(%rbx), %xmm9
    mulsd   %xmm9, %xmm8
    subsd   %xmm8, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   16(%r11), %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, 16(%r11)

    /* F[3] += avisc*(a.DENS*a.VELZ - b.DENS*b.VELZ) */
    movsd   0(%rax), %xmm5
    movsd   24(%rax), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   0(%rbx), %xmm8
    movsd   24(%rbx), %xmm9
    mulsd   %xmm9, %xmm8
    subsd   %xmm8, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   24(%r11), %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, 24(%r11)

    /* F[4] += avisc*(ea - eb) */
    movsd   FR_qs(%rsp), %xmm5
    subsd   FR_dL(%rsp), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   32(%r11), %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, 32(%r11)

.Lskip_face:
    leaq    FR_qp(%rsp), %rax
    leaq    FR_prevp(%rsp), %rbx
    movupd  0(%rax), %xmm0
    movupd  %xmm0, 0(%rbx)
    movupd  16(%rax), %xmm0
    movupd  %xmm0, 16(%rbx)
    movupd  32(%rax), %xmm0
    movupd  %xmm0, 32(%rbx)
    movsd   48(%rax), %xmm0
    movsd   %xmm0, 48(%rbx)

    movq    FR_c(%rsp), %rax
    incq    %rax
    movq    %rax, FR_c(%rsp)
    jmp     .Lloop_c

.Lloop_c_end:
    add     $FR_SIZE, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
.LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.LC_one:
    .double 1.0
.LC_zero:
    .double 0.0
.LC_half:
    .double 0.5
.LC_four:
    .double 4.0
.LC_three:
    .double 3.0
.LC_13_12:
    .double 1.0833333333333333
.LC_quarter:
    .double 0.25
.LC_eps36:
    .double 1e-36
.LC_0_1:
    .double 0.1
.LC_0_6:
    .double 0.6
.LC_0_3:
    .double 0.3
.LC_tinybeta:
    .double 1e-99
.LC_085:
    .double 0.85
.LC_075:
    .double 0.75
.LC_inv010:
    .double 10.0
.LC_inv050:
    .double 2.0
.LC_p1_0:
    .double 0.3333333333333333
.LC_p1_1:
    .double -1.1666666666666667
.LC_p1_2:
    .double 1.8333333333333333
.LC_p2_1:
    .double -0.16666666666666666
.LC_p2_2:
    .double 0.8333333333333334
.LC_p2_3:
    .double 0.3333333333333333
.LC_p3_2:
    .double 0.3333333333333333
.LC_p3_3:
    .double 0.8333333333333334
.LC_p3_4:
    .double -0.16666666666666666
.LC_m1_0:
    .double -0.16666666666666666
.LC_m1_1:
    .double 0.8333333333333334
.LC_m1_2:
    .double 0.3333333333333333
.LC_m2_1:
    .double 0.3333333333333333
.LC_m2_2:
    .double 0.8333333333333334
.LC_m2_3:
    .double -0.16666666666666666
.LC_m3_2:
    .double 1.8333333333333333
.LC_m3_3:
    .double -1.1666666666666667
.LC_m3_4:
    .double 0.3333333333333333
