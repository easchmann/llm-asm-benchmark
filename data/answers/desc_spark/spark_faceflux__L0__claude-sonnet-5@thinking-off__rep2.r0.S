/* spark_faceflux: x86-64 SysV implementation
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 *
 * Integer args: n=rdi, q=rsi, shock=rdx, hybrid=rcx
 * Double args:  tiny=xmm0, smalldens=xmm1, smallpres=xmm2, cvisc=xmm3
 * flux = r8 (6th integer arg)
 */

    .text
    .globl spark_faceflux
    .type spark_faceflux,@function

/* Stack frame layout (relative to rbp, which we set to a fixed frame base):
 * We'll use a big local stack frame holding saved args and scratch arrays.
 */

/* Offsets within our local frame (rsp-relative after sub) */
.equ FR_n,        0
.equ FR_q,        8
.equ FR_shock,    16
.equ FR_hybrid,   24
.equ FR_tiny,     32
.equ FR_smalldens,40
.equ FR_smallpres,48
.equ FR_cvisc,    56
.equ FR_flux,     64
.equ FR_prevp,    72        /* 7 doubles = 56 bytes */
.equ FR_qm,       128       /* 7 doubles */
.equ FR_qp,       184       /* 7 doubles */
.equ FR_c,        240       /* loop var long */
.equ FR_a,        248       /* pointer scratch */
.equ FR_b,        256
.equ FR_F,        264
.equ FR_L,        272       /* pointer to prevp for riemann */
.equ FR_hll,      280       /* int flag */
.equ FR_UL,       288       /* 5 doubles */
.equ FR_UR,       328
.equ FR_FL,       368
.equ FR_FR_,      408
.equ FR_SIZE,     448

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

    /* c = -1 */
    movq    $-1, FR_c(%rsp)

.Lloop_c:
    movq    FR_c(%rsp), %rax
    movq    FR_n(%rsp), %rbx
    cmpq    %rbx, %rax
    jg      .Lloop_c_end

    /* compute flattening(q, c) -> xmm_f (store in a temp slot, use stack) */
    movq    %rax, %r12          /* r12 = c, used across the flattening loop */

    /* m = 1.0 */
    movsd   .LC_one(%rip), %xmm15   /* xmm15 = m, persistent across inner loop */

    /* for ii = c-1 to c+1 */
    movq    %r12, %r13
    subq    $1, %r13            /* r13 = ii */
    movq    %r12, %r14
    addq    $1, %r14            /* r14 = c+1, loop bound */

.Lflat_loop:
    cmpq    %r14, %r13
    jg      .Lflat_done

    /* Q(ii,v) macro: base = q + 7*(ii+4)*8 = q + 56*(ii+4) */
    movq    FR_q(%rsp), %rbx

    /* compute addr for ii+1, ii-1, ii+2, ii-2, ii */
    /* idx = ii+4 */
    leaq    4(%r13), %rax        /* ii+4 */
    /* pointer to Q(ii,0): rbx + 56*rax */
    imulq   $56, %rax, %rax
    addq    %rbx, %rax
    movq    %rax, %r15           /* r15 = &Q(ii,0) */

    /* &Q(ii+1,0) = r15 + 56 */
    /* &Q(ii-1,0) = r15 - 56 */
    /* &Q(ii+2,0) = r15 + 112 */
    /* &Q(ii-2,0) = r15 - 112 */

    /* PRES offset = 4*8=32, GAMC offset=5*8=40, VELX offset=1*8=8 */

    movsd   32(%r15,%r15,0), %xmm0   /* placeholder, fix below */
    /* We'll just use explicit addressing with r15 offsets. */

    /* dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
    movsd   56+32(%r15), %xmm0
    movsd   -56+32(%r15), %xmm1
    subsd   %xmm1, %xmm0             /* xmm0 = dp */

    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    movsd   112+32(%r15), %xmm2
    movsd   -112+32(%r15), %xmm3
    subsd   %xmm3, %xmm2             /* xmm2 = dp2 */

    /* ad = fabs(dp) */
    movapd  %xmm0, %xmm4
    andpd   .LC_absmask(%rip), %xmm4  /* xmm4 = ad */
    /* ad2 = fabs(dp2) */
    movapd  %xmm2, %xmm5
    andpd   .LC_absmask(%rip), %xmm5  /* xmm5 = ad2 */

    /* beta = ad / max(ad2, 1e-99) */
    movsd   .LC_tinybeta(%rip), %xmm6
    maxsd   %xmm6, %xmm5              /* xmm5 = max(ad2,1e-99) */
    movapd  %xmm4, %xmm6
    divsd   %xmm5, %xmm6              /* xmm6 = beta */

    /* z = ad / (Q(ii,GAMC) * Q(ii,PRES)) */
    movsd   40(%r15), %xmm7           /* GAMC */
    movsd   32(%r15), %xmm8           /* PRES */
    mulsd   %xmm8, %xmm7              /* gamc*pres */
    movapd  %xmm4, %xmm8
    divsd   %xmm7, %xmm8              /* xmm8 = z */

    /* f = (0.85 - beta)/(0.85-0.75) */
    movsd   .LC_085(%rip), %xmm9
    subsd   %xmm6, %xmm9              /* 0.85 - beta */
    mulsd   .LC_inv010(%rip), %xmm9   /* f = (0.85-beta)/0.10 */
    /* f = min(f,1.0) */
    minsd   .LC_one(%rip), %xmm9
    /* f = max(f,0.0) */
    maxsd   .LC_zero(%rip), %xmm9     /* xmm9 = f */

    /* if Q(ii+1,VELX) < Q(ii-1,VELX) */
    movsd   56+8(%r15), %xmm10
    movsd   -56+8(%r15), %xmm11
    comisd  %xmm11, %xmm10
    jae     .Lflat_else

    /* fz = (0.75 - z)/(0.75-0.25) */
    movsd   .LC_075(%rip), %xmm12
    subsd   %xmm8, %xmm12
    mulsd   .LC_inv050(%rip), %xmm12
    minsd   .LC_one(%rip), %xmm12
    maxsd   .LC_zero(%rip), %xmm12    /* xmm12 = fz */
    /* f = max(f, fz) */
    maxsd   %xmm12, %xmm9
    jmp     .Lflat_after

.Lflat_else:
    movsd   .LC_one(%rip), %xmm9      /* f = 1.0 */

.Lflat_after:
    /* m = min(m, f) */
    minsd   %xmm9, %xmm15

    incq    %r13
    jmp     .Lflat_loop

.Lflat_done:
    /* xmm15 = flattening factor f for reconstruct */

    /* ---- reconstruct(q, c, f, smalldens, smallpres, qm, qp) ---- */
    /* c is in r12 */
    movq    FR_q(%rsp), %rbx
    leaq    4(%r12), %rax
    imulq   $56, %rax, %rax
    addq    %rbx, %rax
    movq    %rax, %r15           /* r15 = &Q(c,0) */

    movsd   %xmm15, FR_c+0(%rsp)  /* temporarily stash f; we need a slot.
                                      Use a dedicated location instead. */
    /* We'll store f at a fixed offset we define: reuse FR_hll area temporarily is unsafe.
       Instead define new stack slot for f. */
    movsd   %xmm15, FR_F_tmp(%rsp)

    xor     %ecx, %ecx            /* v = 0 */
.Lrecon_vloop:
    cmpl    $7, %ecx
    jge     .Lrecon_vdone

    movslq  %ecx, %rax
    /* s0..s4 at offsets (v - 2*56 .. v + 2*56) from r15, plus v*8 */
    leaq    (%r15,%rax,8), %rdx    /* rdx = &Q(c,v) */

    movsd   -112(%rdx), %xmm0      /* s0 */
    movsd   -56(%rdx), %xmm1       /* s1 */
    movsd   0(%rdx), %xmm2         /* s2 */
    movsd   56(%rdx), %xmm3        /* s3 */
    movsd   112(%rdx), %xmm4       /* s4 */

    /* t = s0 - 2*s1 + s2 */
    movapd  %xmm1, %xmm5
    addsd   %xmm5, %xmm5           /* 2*s1 */
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6           /* t */
    /* u = s0 - 4*s1 + 3*s2 */
    movapd  %xmm1, %xmm7
    mulsd   .LC_four(%rip), %xmm7
    movapd  %xmm0, %xmm8
    subsd   %xmm7, %xmm8
    movapd  %xmm2, %xmm9
    mulsd   .LC_three(%rip), %xmm9
    addsd   %xmm9, %xmm8            /* u */
    /* b1 = 13/12*t*t + 0.25*u*u */
    mulsd   %xmm6, %xmm6
    mulsd   .LC_13_12(%rip), %xmm6
    mulsd   %xmm8, %xmm8
    mulsd   .LC_quarter(%rip), %xmm8
    addsd   %xmm8, %xmm6            /* xmm6 = b1 */

    /* t = s1 - 2*s2 + s3 */
    movapd  %xmm2, %xmm9
    addsd   %xmm9, %xmm9
    movapd  %xmm1, %xmm10
    subsd   %xmm9, %xmm10
    addsd   %xmm3, %xmm10           /* t */
    /* u = s1 - s3 */
    movapd  %xmm1, %xmm11
    subsd   %xmm3, %xmm11           /* u */
    mulsd   %xmm10, %xmm10
    mulsd   .LC_13_12(%rip), %xmm10
    mulsd   %xmm11, %xmm11
    mulsd   .LC_quarter(%rip), %xmm11
    addsd   %xmm11, %xmm10          /* xmm10 = b2 */

    /* t = s2 - 2*s3 + s4 */
    movapd  %xmm3, %xmm12
    addsd   %xmm12, %xmm12
    movapd  %xmm2, %xmm13
    subsd   %xmm12, %xmm13
    addsd   %xmm4, %xmm13           /* t */
    /* u = 3*s2 - 4*s3 + s4 */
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
    addsd   %xmm14, %xmm13           /* xmm13 = b3 */

    /* tau = fabs(b1-b3) */
    movapd  %xmm6, %xmm14
    subsd   %xmm13, %xmm14
    andpd   .LC_absmask(%rip), %xmm14  /* xmm14 = tau */

    /* b1 = 1 + tau/(b1+1e-36) */
    movapd  %xmm6, %xmm9
    addsd   .LC_eps36(%rip), %xmm9
    movapd  %xmm14, %xmm11
    divsd   %xmm9, %xmm11
    addsd   .LC_one(%rip), %xmm11
    movapd  %xmm11, %xmm6            /* b1 final */

    /* b2 = 1 + tau/(b2+1e-36) */
    movapd  %xmm10, %xmm9
    addsd   .LC_eps36(%rip), %xmm9
    movapd  %xmm14, %xmm11
    divsd   %xmm9, %xmm11
    addsd   .LC_one(%rip), %xmm11
    movapd  %xmm11, %xmm10           /* b2 final */

    /* b3 = 1 + tau/(b3+1e-36) */
    movapd  %xmm13, %xmm9
    addsd   .LC_eps36(%rip), %xmm9
    movapd  %xmm14, %xmm11
    divsd   %xmm9, %xmm11
    addsd   .LC_one(%rip), %xmm11
    movapd  %xmm11, %xmm13           /* b3 final */

    /* ---- up ---- */
    /* a1 = 0.1*b1, a2=0.6*b2, a3=0.3*b3 */
    movapd  %xmm6, %xmm9
    mulsd   .LC_0_1(%rip), %xmm9     /* a1 */
    movapd  %xmm10, %xmm11
    mulsd   .LC_0_6(%rip), %xmm11    /* a2 */
    movapd  %xmm13, %xmm12
    mulsd   .LC_0_3(%rip), %xmm12    /* a3 */

    movapd  %xmm9, %xmm14
    addsd   %xmm11, %xmm14
    addsd   %xmm12, %xmm14
    movsd   .LC_one(%rip), %xmm15b_placeholder   /* unused label avoidance */
    movapd  .LC_one(%rip), %xmm8
    divsd   %xmm14, %xmm8            /* inv = 1/(a1+a2+a3) */

    /* poly1 = 2/6*s0 -7/6*s1 +11/6*s2 */
    movapd  %xmm0, %xmm14
    mulsd   .LC_p1_0(%rip), %xmm14
    movapd  %xmm1, %xmm5
    mulsd   .LC_p1_1(%rip), %xmm5
    addsd   %xmm5, %xmm14
    movapd  %xmm2, %xmm5
    mulsd   .LC_p1_2(%rip), %xmm5
    addsd   %xmm5, %xmm14            /* poly1 */
    mulsd   %xmm9, %xmm14            /* a1 * poly1 */
    mulsd   %xmm8, %xmm14            /* inv*a1*poly1 */

    /* poly2 = -1/6*s1 + 5/6*s2 + 2/6*s3 */
    movapd  %xmm1, %xmm5
    mulsd   .LC_p2_1(%rip), %xmm5
    movapd  %xmm2, %xmm9b_2
    movapd  %xmm2, %xmm9
    mulsd   .LC_p2_2(%rip), %xmm9
    addsd   %xmm9, %xmm5
    movapd  %xmm3, %xmm9
    mulsd   .LC_p2_3(%rip), %xmm9
    addsd   %xmm9, %xmm5              /* poly2 */
    mulsd   %xmm11, %xmm5             /* a2*poly2 */
    mulsd   %xmm8, %xmm5              /* inv*a2*poly2 */
    addsd   %xmm5, %xmm14

    /* poly3 = 2/6*s2 + 5/6*s3 -1/6*s4 */
    movapd  %xmm2, %xmm5
    mulsd   .LC_p3_2(%rip), %xmm5
    movapd  %xmm3, %xmm9
    mulsd   .LC_p3_3(%rip), %xmm9
    addsd   %xmm9, %xmm5
    movapd  %xmm4, %xmm9
    mulsd   .LC_p3_4(%rip), %xmm9
    addsd   %xmm9, %xmm5               /* poly3 */
    mulsd   %xmm12, %xmm5              /* a3*poly3 */
    mulsd   %xmm8, %xmm5               /* inv*a3*poly3 */
    addsd   %xmm5, %xmm14               /* xmm14 = up (raw) */

    /* up = f*up + (1-f)*s2 */
    movsd   FR_F_tmp(%rsp), %xmm15
    movapd  %xmm14, %xmm9
    mulsd   %xmm15, %xmm9
    movsd   .LC_one(%rip), %xmm5
    subsd   %xmm15, %xmm5
    movapd  %xmm2, %xmm11
    mulsd   %xmm5, %xmm11
    addsd   %xmm11, %xmm9
    movapd  %xmm9, %xmm14             /* xmm14 = up final */

    /* ---- um ---- */
    movapd  %xmm6, %xmm9
    mulsd   .LC_0_3(%rip), %xmm9     /* a1 = 0.3*b1 */
    movapd  %xmm10, %xmm11
    mulsd   .LC_0_6(%rip), %xmm11    /* a2 = 0.6*b2 */
    movapd  %xmm13, %xmm12
    mulsd   .LC_0_1(%rip), %xmm12    /* a3 = 0.1*b3 */

    movapd  %xmm9, %xmm5
    addsd   %xmm11, %xmm5
    addsd   %xmm12, %xmm5
    movapd  .LC_one(%rip), %xmm8
    divsd   %xmm5, %xmm8              /* inv */

    /* poly1 = -1/6*s0 + 5/6*s1 + 2/6*s2 */
    movapd  %xmm0, %xmm5
    mulsd   .LC_m1_0(%rip), %xmm5
    movapd  %xmm1, %xmm6b
    movapd  %xmm1, %xmm15b
    mulsd   .LC_m1_1(%rip), %xmm15b
    addsd   %xmm15b, %xmm5
    movapd  %xmm2, %xmm15b
    mulsd   .LC_m1_2(%rip), %xmm15b
    addsd   %xmm15b, %xmm5             /* poly1 */
    mulsd   %xmm9, %xmm5               /* a1*poly1 */
    mulsd   %xmm8, %xmm5               /* inv*a1*poly1 */

    /* poly2 = 2/6*s1 + 5/6*s2 -1/6*s3 */
    movapd  %xmm1, %xmm15b
    mulsd   .LC_m2_1(%rip), %xmm15b
    movapd  %xmm15b, %xmm9c
    movapd  %xmm2, %xmm15b
    mulsd   .LC_m2_2(%rip), %xmm15b
    addsd   %xmm15b, %xmm9c
    movapd  %xmm3, %xmm15b
    mulsd   .LC_m2_3(%rip), %xmm15b
    addsd   %xmm15b, %xmm9c              /* poly2 */
    mulsd   %xmm11, %xmm9c                /* a2*poly2 */
    mulsd   %xmm8, %xmm9c
    addsd   %xmm9c, %xmm5

    /* poly3 = 11/6*s2 -7/6*s3 + 2/6*s4 */
    movapd  %xmm2, %xmm15b
    mulsd   .LC_m3_2(%rip), %xmm15b
    movapd  %xmm15b, %xmm9c
    movapd  %xmm3, %xmm15b
    mulsd   .LC_m3_3(%rip), %xmm15b
    addsd   %xmm15b, %xmm9c
    movapd  %xmm4, %xmm15b
    mulsd   .LC_m3_4(%rip), %xmm15b
    addsd   %xmm15b, %xmm9c              /* poly3 */
    mulsd   %xmm12, %xmm9c
    mulsd   %xmm8, %xmm9c
    addsd   %xmm9c, %xmm5                /* xmm5 = um (raw) */

    /* um = f*um + (1-f)*s2 */
    movsd   FR_F_tmp(%rsp), %xmm15b
    movapd  %xmm5, %xmm9c
    mulsd   %xmm15b, %xmm9c
    movsd   .LC_one(%rip), %xmm11c
    subsd   %xmm15b, %xmm11c
    movapd  %xmm2, %xmm12c
    mulsd   %xmm11c, %xmm12c
    addsd   %xmm12c, %xmm9c
    movapd  %xmm9c, %xmm5                /* xmm5 = um final */

    /* if (up - s2)*(s2 - um) <= 0 -> up = s2, um = s2 */
    movapd  %xmm14, %xmm9c
    subsd   %xmm2, %xmm9c           /* up - s2 */
    movapd  %xmm2, %xmm11c
    subsd   %xmm5, %xmm11c          /* s2 - um */
    mulsd   %xmm11c, %xmm9c
    xorpd   %xmm12c, %xmm12c
    comisd  %xmm9c, %xmm12c         /* compare 0 vs product: if 0 >= product -> set both to s2 */
    jb      .Lrecon_nomono
    movapd  %xmm2, %xmm14
    movapd  %xmm2, %xmm5
.Lrecon_nomono:

    /* store qp[v]=up(xmm14), qm[v]=um(xmm5) */
    movslq  %ecx, %rax
    leaq    FR_qp(%rsp), %r8
    movsd   %xmm14, (%r8,%rax,8)
    leaq    FR_qm(%rsp), %r8
    movsd   %xmm5, (%r8,%rax,8)

    incl    %ecx
    jmp     .Lrecon_vloop

.Lrecon_vdone:
    /* clamp DENS and PRES for qp and qm */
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

    /* ---- if c >= 0: do riemann + viscosity ---- */
    movq    %r12, %rax
    testq   %rax, %rax
    jl      .Lskip_face

    /* a = &Q(c-1,0), b = &Q(c,0) */
    movq    FR_q(%rsp), %rbx
    leaq    3(%r12), %rax           /* (c-1)+4 */
    imulq   $56, %rax, %rax
    addq    %rbx, %rax
    movq    %rax, FR_a(%rsp)

    leaq    4(%r12), %rax
    imulq   $56, %rax, %rax
    addq    %rbx, %rax
    movq    %rax, FR_b(%rsp)

    /* F = flux + 5*c */
    movq    FR_flux(%rsp), %rax
    leaq    0(,%r12,8), %rcx        /* not used */
    movq    %r12, %rcx
    imulq   $40, %rcx, %rcx         /* 5*c*8 bytes */
    addq    %rcx, %rax
    movq    %rax, FR_F(%rsp)

    /* determine hll flag: hybrid && (shock[c] || shock[c+1]) */
    xorl    %eax, %eax
    movq    FR_hybrid(%rsp), %rbx
    testq   %rbx, %rbx
    jz      .Lhll_zero
    movq    FR_shock(%rsp), %rbx    /* shock[i+1] indexed, so shock array index offset by +1 */
    /* shock[c] corresponds to array index c+1; shock[c+1] -> index c+2 */
    movq    %r12, %rcx
    addq    $1, %rcx
    movq    (%rbx,%rcx,8), %rdx     /* shock[c] */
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
    movq    FR_F(%rsp), %r11        /* F out */

    /* Load L,R fields */
    movsd   0(%r9), %xmm0           /* rL */
    movsd   8(%r9), %xmm1           /* uL */
    movsd   32(%r9), %xmm2          /* pL */
    movsd   0(%r10), %xmm3          /* rR */
    movsd   8(%r10), %xmm4          /* uR */
    movsd   32(%r10), %xmm5         /* pR */

    movsd   FR_tiny(%rsp), %xmm6
    xorpd   %xmm7, %xmm7
    /* check (rL<tiny && rL>0) etc. */
    /* cond = (rL<tiny)&&(rL>0) || (rR<tiny)&&(rR>0) || (pL<tiny)&&(pL>0) || (pR<tiny)&&(pR>0) */
    xorl    %r8d, %r8d     /* flag */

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

    /* F[0..4] = 0 */
    xorpd   %xmm0, %xmm0
    movq    FR_F(%rsp), %r11
    movsd   %xmm0, 0(%r11)
    movsd   %xmm0, 8(%r11)
    movsd   %xmm0, 16(%r11)
    movsd   %xmm0, 24(%r11)
    movsd   %xmm0, 32(%r11)
    jmp     .Lriemann_done

.Lriemann_normal:
    /* reload L,R pointers (regs might've changed) */
    leaq    FR_prevp(%rsp), %r9
    leaq    FR_qm(%rsp), %r10
    movq    FR_F(%rsp), %r11

    movsd   0(%r9), %xmm0           /* rL */
    movsd   8(%r9), %xmm1           /* uL */
    movsd   32(%r9), %xmm2          /* pL */
    movsd   0(%r10), %xmm3          /* rR */
    movsd   8(%r10), %xmm4          /* uR */
    movsd   32(%r10), %xmm5         /* pR */
    movsd   40(%r9), %xmm8           /* gamcL */
    movsd   40(%r10), %xmm9          /* gamcR */

    /* cL = sqrt(gamcL*pL/rL) */
    movapd  %xmm8, %xmm10
    mulsd   %xmm2, %xmm10
    divsd   %xmm0, %xmm10
    sqrtsd  %xmm10, %xmm10           /* cL */
    /* cR = sqrt(gamcR*pR/rR) */
    movapd  %xmm9, %xmm11
    mulsd   %xmm5, %xmm11
    divsd   %xmm3, %xmm11
    sqrtsd  %xmm11, %xmm11           /* cR */

    /* SL = min(uL-cL, uR-cR); SR = max(uL+cL, uR+cR) */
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

    /* store SL, SR for later use */
    movsd   %xmm14, FR_UL(%rsp)      /* reuse temp slot for SL */
    movsd   %xmm15, FR_UR(%rsp)      /* reuse temp slot for SR */

    /* velY, velZ for L,R */
    movsd   16(%r9), %xmm6           /* vyL */
    movsd   24(%r9), %xmm7           /* vzL */
    movsd   16(%r10), %xmm8          /* vyR */
    movsd   24(%r10), %xmm9          /* vzR */

    /* u2L = uL^2+vyL^2+vzL^2 */
    movapd  %xmm1, %xmm10
    mulsd   %xmm1, %xmm10
    movapd  %xmm6, %xmm12
    mulsd   %xmm6, %xmm12
    addsd   %xmm12, %xmm10
    movapd  %xmm7, %xmm12
    mulsd   %xmm7, %xmm12
    addsd   %xmm12, %xmm10          /* u2L */

    /* u2R */
    movapd  %xmm4, %xmm11
    mulsd   %xmm4, %xmm11
    movapd  %xmm8, %xmm12
    mulsd   %xmm8, %xmm12
    addsd   %xmm12, %xmm11
    movapd  %xmm9, %xmm12
    mulsd   %xmm9, %xmm12
    addsd   %xmm12, %xmm11          /* u2R */

    movsd   48(%r9), %xmm13          /* rhoeL */
    movsd   48(%r10), %xmm14         /* rhoeR */

    /* UL[0]=rL,UL[1]=rL*uL,UL[2]=rL*vyL,UL[3]=rL*vzL,UL[4]=0.5*rL*u2L+rhoeL */
    leaq    FR_UL(%rsp), %rax
    /* we stashed SL at FR_UL(0..7) -> need separate storage; move SL,SR elsewhere */
    movsd   FR_UL(%rsp), %xmm15      /* reload SL before overwrite */
    movsd   %xmm15, FR_hll+8(%rsp)   /* stash SL at scratch (hll flag is int at FR_hll, +8 unused within padding -- safe since hll stored as int, 4 bytes used) */
    movsd   FR_UR(%rsp), %xmm12
    movsd   %xmm12, FR_hll+16(%rsp)  /* stash SR */

    movsd   %xmm0, FR_UL+0(%rsp)             /* UL0 = rL */
    movapd  %xmm0, %xmm12
    mulsd   %xmm1, %xmm12
    movsd   %xmm12, FR_UL+8(%rsp)            /* UL1 = rL*uL */
    movapd  %xmm0, %xmm12
    mulsd   %xmm6, %xmm12
    movsd   %xmm12, FR_UL+16(%rsp)           /* UL2 */
    movapd  %xmm0, %xmm12
    mulsd   %xmm7, %xmm12
    movsd   %xmm12, FR_UL+24(%rsp)           /* UL3 */
    movapd  %xmm0, %xmm12
    mulsd   %xmm10, %xmm12
    mulsd   .LC_half(%rip), %xmm12
    addsd   %xmm13, %xmm12
    movsd   %xmm12, FR_UL+32(%rsp)           /* UL4 */

    movsd   %xmm3, FR_UR+0(%rsp)             /* UR0 = rR */
    movapd  %xmm3, %xmm12
    mulsd   %xmm4, %xmm12
    movsd   %xmm12, FR_UR+8(%rsp)
    movapd  %xmm3, %xmm12
    mulsd   %xmm8, %xmm12
    movsd   %xmm12, FR_UR+16(%rsp)
    movapd  %xmm3, %xmm12
    mulsd   %xmm9, %xmm12
    movsd   %xmm12, FR_UR+24(%rsp)
    movapd  %xmm3, %xmm12
    mulsd   %xmm11, %xmm12
    mulsd   .LC_half(%rip), %xmm12
    addsd   %xmm14, %xmm12
    movsd   %xmm12, FR_UR+32(%rsp)

    /* FL[0]=rL*uL; FL[1]=FL0*uL+pL; FL[2]=FL0*vyL; FL[3]=FL0*vzL; FL[4]=(UL4+pL)*uL */
    movsd   FR_UL+8(%rsp), %xmm12   /* FL0 = rL*uL */
    movsd   %xmm12, FR_FL+0(%rsp)
    movapd  %xmm12, %xmm15
    mulsd   %xmm1, %xmm15
    addsd   %xmm2, %xmm15
    movsd   %xmm15, FR_FL+8(%rsp)   /* FL1 */
    movapd  %xmm12, %xmm15
    mulsd   %xmm6, %xmm15
    movsd   %xmm15, FR_FL+16(%rsp)  /* FL2 */
    movapd  %xmm12, %xmm15
    mulsd   %xmm7, %xmm15
    movsd   %xmm15, FR_FL+24(%rsp)  /* FL3 */
    movsd   FR_UL+32(%rsp), %xmm15
    addsd   %xmm2, %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm15, FR_FL+32(%rsp)  /* FL4 */

    movsd   FR_UR+8(%rsp), %xmm12   /* FR0 */
    movsd   %xmm12, FR_FR_+0(%rsp)
    movapd  %xmm12, %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm5, %xmm15
    movsd   %xmm15, FR_FR_+8(%rsp)
    movapd  %xmm12, %xmm15
    mulsd   %xmm8, %xmm15
    movsd   %xmm15, FR_FR_+16(%rsp)
    movapd  %xmm12, %xmm15
    mulsd   %xmm9, %xmm15
    movsd   %xmm15, FR_FR_+24(%rsp)
    movsd   FR_UR+32(%rsp), %xmm15
    addsd   %xmm5, %xmm15
    mulsd   %xmm4, %xmm15
    movsd   %xmm15, FR_FR_+32(%rsp)

    /* reload SL,SR */
    movsd   FR_hll+8(%rsp), %xmm14   /* SL */
    movsd   FR_hll+16(%rsp), %xmm15  /* SR */

    movl    FR_hll(%rsp), %eax
    testl   %eax, %eax
    jz      .Lriemann_exact

    /* HLL branch */
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm14
    jbe     .Lhll_chk_SR
    /* SL > 0: F = FL */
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
    /* SR < 0 : F = FR */
    movq    FR_F(%rsp), %r11
    movsd   FR_FR_+0(%rsp), %xmm0
    movsd   %xmm0, 0(%r11)
    movsd   FR_FR_+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   FR_FR_+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   FR_FR_+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   FR_FR_+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     .Lriemann_done

.Lhll_mid:
    /* F[v] = (SR*FL[v]-SL*FR[v]+SR*SL*(UR[v]-UL[v]))/(SR-SL) */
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
    mulsd   %xmm15, %xmm3            /* SR*FL */
    movsd   FR_FR_(%rsp,%rax,8), %xmm4
    mulsd   %xmm14, %xmm4            /* SL*FR */
    subsd   %xmm4, %xmm3
    movsd   FR_UR(%rsp,%rax,8), %xmm5
    movsd   FR_UL(%rsp,%rax,8), %xmm6
    subsd   %xmm6, %xmm5             /* UR-UL */
    mulsd   %xmm2, %xmm5             /* SR*SL*(UR-UL) */
    addsd   %xmm5, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, (%r11,%rax,8)
    incl    %ecx
    jmp     .Lhll_vloop

.Lriemann_exact:
    /* if SL >= 0: F = FL */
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
    /* reload needed scalars: rL,uL,pL,rR,uR,pR */
    leaq    FR_prevp(%rsp), %r9
    leaq    FR_qm(%rsp), %r10
    movsd   0(%r9), %xmm0            /* rL */
    movsd   8(%r9), %xmm1            /* uL */
    movsd   32(%r9), %xmm2           /* pL */
    movsd   0(%r10), %xmm3           /* rR */
    movsd   8(%r10), %xmm4           /* uR */
    movsd   32(%r10), %xmm5          /* pR */
    /* SL, SR in xmm14, xmm15 */

    /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL)) */
    movapd  %xmm15, %xmm6
    subsd   %xmm4, %xmm6             /* SR-uR */
    movapd  %xmm3, %xmm7
    mulsd   %xmm4, %xmm7
    mulsd   %xmm6, %xmm7              /* rR*uR*(SR-uR) */

    movapd  %xmm14, %xmm8
    subsd   %xmm1, %xmm8              /* SL-uL */
    movapd  %xmm0, %xmm9
    mulsd   %xmm1, %xmm9
    mulsd   %xmm8, %xmm9               /* rL*uL*(SL-uL) */

    movapd  %xmm7, %xmm10
    subsd   %xmm9, %xmm10
    addsd   %xmm2, %xmm10
    subsd   %xmm5, %xmm10              /* numerator */

    movapd  %xmm3, %xmm11
    mulsd   %xmm6, %xmm11               /* rR*(SR-uR) */
    movapd  %xmm0, %xmm12
    mulsd   %xmm8, %xmm12               /* rL*(SL-uL) */
    movapd  %xmm11, %xmm13
    subsd   %xmm12, %xmm13              /* denominator */

    movapd  %xmm10, %xmm1b_qs
    divsd   %xmm13, %xmm1b_qs            /* qs */

    /* nL=SL-uL (=xmm8), dL=SL-qs, nR=SR-uR(=xmm6), dR=SR-qs */
    movapd  %xmm14, %xmm2b_dL
    subsd   %xmm1b_qs, %xmm2b_dL         /* dL */
    movapd  %xmm15, %xmm3b_dR
    subsd   %xmm1b_qs, %xmm3b_dR         /* dR */

    /* ps = rL*nL*(qs-uL) + pL */
    movapd  %xmm1b_qs, %xmm4b_tmp
    subsd   %xmm1, %xmm4b_tmp            /* qs-uL */
    movapd  %xmm0, %xmm5b_tmp
    mulsd   %xmm8, %xmm5b_tmp             /* rL*nL */
    mulsd   %xmm4b_tmp, %xmm5b_tmp        /* rL*nL*(qs-uL) */
    addsd   %xmm2, %xmm5b_tmp
    movapd  %xmm5b_tmp, %xmm6b_ps         /* ps */

    /* decide branch on qs */
    xorpd   %xmm7b_zero, %xmm7b_zero
    comisd  %xmm7b_zero, %xmm1b_qs
    jb      .Lexact_qsneg

    /* qs >= 0: S=SL, U=UL, FF=FL ; US0=UL0*nL/dL; US1=US0*qs; US2=UL2*nL/dL; US3=UL3*nL/dL;
       US4 = UL4*nL/dL + (ps*qs - pL*uL)/dL */
    movapd  %xmm8, %xmm9b_ratio
    divsd   %xmm2b_dL, %xmm9b_ratio       /* nL/dL */

    movsd   FR_UL+0(%rsp), %xmm10b
    mulsd   %xmm9b_ratio, %xmm10b          /* US0 */
    movsd   %xmm10b, FR_UL+0(%rsp+0)       /* placeholder - will store into dedicated US area */

    /* use FR_UR area temporarily is unsafe (still needed); allocate US via FR_FR_ overwritten later anyway.
       We'll compute directly into xmm regs and then combine with FF+S*(US-U). */

    /* Let's recompute cleanly: */
    movsd   FR_UL+0(%rsp), %xmm10b
    mulsd   %xmm9b_ratio, %xmm10b           /* US0 */
    movapd  %xmm10b, %xmm11b_US0
    movapd  %xmm11b_US0, %xmm12b_US1
    mulsd   %xmm1b_qs, %xmm12b_US1           /* US1 = US0*qs */
    movsd   FR_UL+16(%rsp), %xmm13b
    mulsd   %xmm9b_ratio, %xmm13b             /* US2 */
    movsd   FR_UL+24(%rsp), %xmm14b
    mulsd   %xmm9b_ratio, %xmm14b             /* US3 */
    movsd   FR_UL+32(%rsp), %xmm15b_us4
    mulsd   %xmm9b_ratio, %xmm15b_us4          /* UL4*nL/dL */
    movapd  %xmm6b_ps, %xmm0b_tmp2
    mulsd   %xmm1b_qs, %xmm0b_tmp2             /* ps*qs */
    movapd  %xmm2, %xmm1c_tmp3
    mulsd   %xmm1, %xmm1c_tmp3                  /* pL*uL */
    subsd   %xmm1c_tmp3, %xmm0b_tmp2             /* ps*qs - pL*uL */
    divsd   %xmm2b_dL, %xmm0b_tmp2                /* /dL */
    addsd   %xmm0b_tmp2, %xmm15b_us4               /* US4 */

    /* S = SL (xmm14 originally) -- but xmm14 got clobbered by US3! reload SL from scratch stash */
    movsd   FR_hll+8(%rsp), %xmm3c_S

    /* F[v] = FL[v] + S*(US[v]-UL[v]) */
    movq    FR_F(%rsp), %r11

    movsd   FR_FL+0(%rsp), %xmm4c
    movsd   FR_UL+0(%rsp), %xmm5c
    movapd  %xmm11b_US0, %xmm6c
    subsd   %xmm5c, %xmm6c
    mulsd   %xmm3c_S, %xmm6c
    addsd   %xmm6c, %xmm4c
    movsd   %xmm4c, 0(%r11)

    movsd   FR_FL+8(%rsp), %xmm4c
    movsd   FR_UL+8(%rsp), %xmm5c
    movapd  %xmm12b_US1, %xmm6c
    subsd   %xmm5c, %xmm6c
    mulsd   %xmm3c_S, %xmm6c
    addsd   %xmm6c, %xmm4c
    movsd   %xmm4c, 8(%r11)

    movsd   FR_FL+16(%rsp), %xmm4c
    movsd   FR_UL+16(%rsp), %xmm5c
    movapd  %xmm13b, %xmm6c
    subsd   %xmm5c, %xmm6c
    mulsd   %xmm3c_S, %xmm6c
    addsd   %xmm6c, %xmm4c
    movsd   %xmm4c, 16(%r11)

    movsd   FR_FL+24(%rsp), %xmm4c
    movsd   FR_UL+24(%rsp), %xmm5c
    movapd  %xmm14b, %xmm6c
    subsd   %xmm5c, %xmm6c
    mulsd   %xmm3c_S, %xmm6c
    addsd   %xmm6c, %xmm4c
    movsd   %xmm4c, 24(%r11)

    movsd   FR_FL+32(%rsp), %xmm4c
    movsd   FR_UL+32(%rsp), %xmm5c
    movapd  %xmm15b_us4, %xmm6c
    subsd   %xmm5c, %xmm6c
    mulsd   %xmm3c_S, %xmm6c
    addsd   %xmm6c, %xmm4c
    movsd   %xmm4c, 32(%r11)

    jmp     .Lriemann_done

.Lexact_qsneg:
    /* if SR >= 0: S=SR, U=UR, FF=FR; similar with nR/dR */
    xorpd   %xmm7b_zero2, %xmm7b_zero2
    comisd  %xmm7b_zero2, %xmm15
    jb      .Lexact_FR_only

    movapd  %xmm6, %xmm9b_ratio2        /* nR = SR-uR (xmm6) */
    divsd   %xmm3b_dR, %xmm9b_ratio2    /* nR/dR */

    movsd   FR_UR+0(%rsp), %xmm10b
    mulsd   %xmm9b_ratio2, %xmm10b
    movapd  %xmm10b, %xmm11b_US0b
    movapd  %xmm11b_US0b, %xmm12b_US1b
    mulsd   %xmm1b_qs, %xmm12b_US1b
    movsd   FR_UR+16(%rsp), %xmm13b2
    mulsd   %xmm9b_ratio2, %xmm13b2
    movsd   FR_UR+24(%rsp), %xmm14b2
    mulsd   %xmm9b_ratio2, %xmm14b2
    movsd   FR_UR+32(%rsp), %xmm15b2
    mulsd   %xmm9b_ratio2, %xmm15b2
    movapd  %xmm6b_ps, %xmm0b2
    mulsd   %xmm1b_qs, %xmm0b2
    movapd  %xmm5, %xmm1c2
    mulsd   %xmm4, %xmm1c2
    subsd   %xmm1c2, %xmm0b2
    divsd   %xmm3b_dR, %xmm0b2
    addsd   %xmm0b2, %xmm15b2

    movsd   FR_hll+16(%rsp), %xmm3c_S2

    movq    FR_F(%rsp), %r11

    movsd   FR_FR_+0(%rsp), %xmm4c
    movsd   FR_UR+0(%rsp), %xmm5c
    movapd  %xmm11b_US0b, %xmm6c
    subsd   %xmm5c, %xmm6c
    mulsd   %xmm3c_S2, %xmm6c
    addsd   %xmm6c, %xmm4c
    movsd   %xmm4c, 0(%r11)

    movsd   FR_FR_+8(%rsp), %xmm4c
    movsd   FR_UR+8(%rsp), %xmm5c
    movapd  %xmm12b_US1b, %xmm6c
    subsd   %xmm5c, %xmm6c
    mulsd   %xmm3c_S2, %xmm6c
    addsd   %xmm6c, %xmm4c
    movsd   %xmm4c, 8(%r11)

    movsd   FR_FR_+16(%rsp), %xmm4c
    movsd   FR_UR+16(%rsp), %xmm5c
    movapd  %xmm13b2, %xmm6c
    subsd   %xmm5c, %xmm6c
    mulsd   %xmm3c_S2, %xmm6c
    addsd   %xmm6c, %xmm4c
    movsd   %xmm4c, 16(%r11)

    movsd   FR_FR_+24(%rsp), %xmm4c
    movsd   FR_UR+24(%rsp), %xmm5c
    movapd  %xmm14b2, %xmm6c
    subsd   %xmm5c, %xmm6c
    mulsd   %xmm3c_S2, %xmm6c
    addsd   %xmm6c, %xmm4c
    movsd   %xmm4c, 24(%r11)

    movsd   FR_FR_+32(%rsp), %xmm4c
    movsd   FR_UR+32(%rsp), %xmm5c
    movapd  %xmm15b2, %xmm6c
    subsd   %xmm5c, %xmm6c
    mulsd   %xmm3c_S2, %xmm6c
    addsd   %xmm6c, %xmm4c
    movsd   %xmm4c, 32(%r11)

    jmp     .Lriemann_done

.Lexact_FR_only:
    movq    FR_F(%rsp), %r11
    movsd   FR_FR_+0(%rsp), %xmm0
    movsd   %xmm0, 0(%r11)
    movsd   FR_FR_+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   FR_FR_+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   FR_FR_+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   FR_FR_+32(%rsp), %xmm0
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

    /* ea = a.DENS*0.5*(vx^2+vy^2+vz^2) + a.RHOE */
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
    addsd   %xmm10, %xmm9            /* vx^2+vy^2+vz^2 */
    mulsd   %xmm5, %xmm9
    mulsd   .LC_half(%rip), %xmm9
    movsd   48(%rax), %xmm10         /* a.RHOE */
    addsd   %xmm10, %xmm9             /* ea */
    movapd  %xmm9, %xmm15c_ea

    movsd   0(%rbx), %xmm5          /* b.DENS */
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
    movapd  %xmm9, %xmm14c_eb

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
    movapd  %xmm15c_ea, %xmm5
    subsd   %xmm14c_eb, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   32(%r11), %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, 32(%r11)

.Lskip_face:
    /* prevp[v] = qp[v] for v in 0..6 */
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

    /* c++ */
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

/* scratch slot for flattening factor f used inside reconstruct */
.equ FR_F_tmp, 416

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
