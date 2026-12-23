/* spark_faceflux.S
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 *
 * GNU assembler, AT&T syntax, x86-64 System V.
 */

    .text
    .globl spark_faceflux
    .type spark_faceflux,@function

/* ---- stack layout for locals (relative to rbp) ----
 *
 * We precompute for each cell C = -1 .. n (that's n+2 cells), the
 * reconstructed Q+ and Q- states (7 doubles each), by first computing
 * flattening coefficient f_C, then per-variable WENO reconstruction.
 *
 * We store two scratch arrays of size (n+2)*7 doubles each: qp[], qm[].
 * We also need f~ per cell (for C-1..n+1 range, i.e. n+... ) - we compute
 * f~ for j = -2 .. n+1 (n+4 values), then f_C = min of 3 neighbors.
 *
 * All allocated on stack via alloca-like rsp adjustment.
 */

    /* offsets into per-call saved args on stack (we copy registers to
       stack because we need many general regs across the whole function) */
    .equ SAVE_N,        0
    .equ SAVE_Q,        8
    .equ SAVE_SHOCK,    16
    .equ SAVE_HYBRID,   24
    .equ SAVE_TINY,     32
    .equ SAVE_SMALLD,   40
    .equ SAVE_SMALLP,   48
    .equ SAVE_CVISC,    56
    .equ SAVE_FLUX,     64
    .equ SAVE_FTILDE,   72   /* pointer to ftilde array */
    .equ SAVE_QP,       80   /* pointer to qp array */
    .equ SAVE_QM,       88   /* pointer to qm array */
    .equ FRAME_SIZE,    96

spark_faceflux:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    /* save callee-saved regs; align stack later */

    sub  $FRAME_SIZE, %rsp

    mov  %rdi, SAVE_N(%rsp)
    mov  %rsi, SAVE_Q(%rsp)
    mov  %rdx, SAVE_SHOCK(%rsp)
    mov  %rcx, SAVE_HYBRID(%rsp)
    movsd %xmm0, SAVE_TINY(%rsp)
    movsd %xmm1, SAVE_SMALLD(%rsp)
    movsd %xmm2, SAVE_SMALLP(%rsp)
    movsd %xmm3, SAVE_CVISC(%rsp)
    mov  %r8, SAVE_FLUX(%rsp)

    /* n is at least 1 */
    mov  SAVE_N(%rsp), %r15     /* r15 = n */

    /* ftilde array: indices j = -2 .. n+1  => count = n+4, store at idx j+2 */
    /* qp/qm arrays: indices C = -1 .. n => count = n+2, store at idx C+1, 7 doubles each */

    lea  4(%r15), %rax          /* n+4 */
    shl  $3, %rax               /* *8 bytes */
    mov  %rax, %r14             /* size of ftilde array in bytes */

    lea  2(%r15), %rbx          /* n+2 */
    imul $7, %rbx, %rbx
    shl  $3, %rbx               /* *8 bytes */
    mov  %rbx, %r13             /* size of qp/qm array in bytes each */

    /* total stack needed = r14 + 2*r13, 16-byte align */
    mov  %r14, %rax
    add  %r13, %rax
    add  %r13, %rax
    add  $31, %rax
    and  $-16, %rax
    sub  %rax, %rsp

    mov  %rsp, %rax
    mov  %rax, SAVE_FTILDE(%rsp0_dummy_unused) /* placeholder, fixed below */

    .equ ZZZ,0
    jmp after_alloc_fix

after_alloc_fix:
    /* Recompute pointers properly: ftilde at rsp, qp after it, qm after that */
    mov  %rsp, %rax
    /* store pointer into the frame area which is ABOVE current rsp (safe, fixed offset from rbp) */
    mov  %rax, %r12              /* r12 = ftilde base */
    add  %r14, %rax
    mov  %rax, %r11              /* r11 = qp base */
    add  %r13, %rax
    mov  %rax, %r10              /* r10 = qm base */

    /* We need these pointers to survive the whole function; keep in r12,r11,r10 (callee not using) */

    /* ============================================================
     * Phase 1: compute ftilde[j] for j = -2 .. n+1
     * ftilde index: idx = j+2, 0 .. n+3
     * q layout: q[7*(i+4)+v]; i ranges -4..n+3
     * Need p = q[...+4], gamma = q[...+5], u = q[...+1]
     * Delta p_j = |p_{j+1}-p_{j-1}|
     * b_j = Delta p_j / max(eta, |p_{j+2}-p_{j-2}|)
     * Z_j = Delta p_j / (gamma_j * p_j)
     * a_j = clamp01((0.85-b_j)/0.10)
     * if u_{j+1} < u_{j-1}:
     *    ftilde = max(a_j, clamp01((0.75-Z_j)/0.50))
     * else ftilde = 1
     * ============================================================ */

    mov  SAVE_Q(%rsp), %r9       /* q pointer; but rsp changed... need SAVE area accessible */
    /* SAVE_* offsets were relative to rsp at entry to this stack frame (after sub FRAME_SIZE),
       but we then did another sub %rsp. We must use rbp-relative or recompute addresses. */
    jmp fix_addressing

fix_addressing:
    /* Redefine access to saved args via rbp. Saved args are at rbp - (FRAME_SIZE+40) roughly.
       To keep it simple and robust, let's just recompute: original rsp after prologue pushes
       and before sub FRAME_SIZE was rbp - 40 (5 pushes *8). Then SAVE area is at that rsp.
       After "sub FRAME_SIZE", SAVE area address = (rbp-40) - FRAME_SIZE .. but we did sub again
       for the dynamic allocation, so SAVE area is NOT at current rsp anymore, but it is at a
       FIXED address relative to rbp regardless of later rsp changes. */
    .equ SAVEBASE_OFF, 40        /* 5 pushed regs * 8 */
    jmp real_start

real_start:
    /* SAVE area address = rbp - SAVEBASE_OFF - FRAME_SIZE + offset */
    lea  -(SAVEBASE_OFF+FRAME_SIZE)(%rbp), %rbx
    /* rbx = base of save area (equivalent to old rsp value at "sub FRAME_SIZE" point) */

    mov  (%rbx), %r15            /* n */
    mov  8(%rbx), %r9            /* q */
    mov  16(%rbx), %r8           /* shock */
    mov  24(%rbx), %rcx          /* hybrid */
    movsd 32(%rbx), %xmm8        /* tiny */
    movsd 40(%rbx), %xmm9        /* smalldens */
    movsd 48(%rbx), %xmm10       /* smallpres */
    movsd 56(%rbx), %xmm11       /* cvisc */
    mov  64(%rbx), %rdx          /* flux */

    mov  %r9,  %rsi              /* rsi = q base, cell i at q + (i+4)*56 */
    mov  %rdx, %rdi              /* rdi = flux base */
    mov  %r8,  %r14              /* r14 = shock base (long array), shock[i+1] at (i+1)*8 */
    mov  %rcx, %r13              /* r13 = hybrid */

    /* constants */
    movsd eta_const(%rip), %xmm15
    movsd c0p85(%rip), %xmm14
    movsd cinv0p10(%rip), %xmm13
    movsd c0p75(%rip), %xmm12

    /* loop j = -2 .. n+1 ; idx = j+2 from 0 to n+3 */
    mov  $-2, %rax               /* j */
L_ftilde_loop:
    cmp  %r15, %rax
    jg   L_ftilde_done
    /* compute cell addresses: cell(i) = rsi + (i+4)*56 */
    mov  %rax, %rcx
    add  $4, %rcx
    imul $56, %rcx, %rcx
    add  %rsi, %rcx               /* rcx = &q[cell j] */

    /* p_{j-1}, p_{j+1} : offset +32 (4*8) from cell base; cell stride 56 */
    mov  %rcx, %r8
    sub  $56, %r8
    movsd 32(%r8), %xmm0          /* p_{j-1} */
    mov  %rcx, %r9
    add  $56, %r9
    movsd 32(%r9), %xmm1          /* p_{j+1} */
    movapd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    andpd abs_mask(%rip), %xmm2   /* Delta p_j */

    /* p_{j-2}, p_{j+2} */
    mov  %r8, %r10
    sub  $56, %r10
    movsd 32(%r10), %xmm3         /* p_{j-2} */
    mov  %r9, %r11
    add  $56, %r11
    movsd 32(%r11), %xmm4         /* p_{j+2} */
    movapd %xmm4, %xmm5
    subsd %xmm3, %xmm5
    andpd abs_mask(%rip), %xmm5   /* |p_{j+2}-p_{j-2}| */
    maxsd %xmm15, %xmm5           /* max(eta, ...) */

    movapd %xmm2, %xmm6
    divsd %xmm5, %xmm6            /* b_j */

    /* Z_j = Delta p_j / (gamma_j * p_j) */
    movsd 40(%rcx), %xmm7         /* gamma_j */
    movsd 32(%rcx), %xmm0         /* p_j */
    mulsd %xmm0, %xmm7            /* gamma_j*p_j */
    movapd %xmm2, %xmm0
    divsd %xmm7, %xmm0            /* Z_j */

    /* a_j = clamp01((0.85-b_j)*10) */
    movapd %xmm14, %xmm1
    subsd %xmm6, %xmm1
    mulsd %xmm13, %xmm1
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm1
    movsd c1p0(%rip), %xmm4
    minsd %xmm4, %xmm1            /* a_j in xmm1 */

    /* u_{j+1}, u_{j-1} : offset +8 */
    movsd 8(%r9), %xmm5           /* u_{j+1} */
    movsd 8(%r8), %xmm6           /* u_{j-1} */
    comisd %xmm6, %xmm5           /* compare u_{j+1} vs u_{j-1} */
    jae  L_ftilde_one

    /* c_j = clamp01((0.75-Z_j)*2) */
    movapd %xmm12, %xmm2
    subsd %xmm0, %xmm2
    movsd c2p0(%rip), %xmm3
    mulsd %xmm3, %xmm2
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2
    movsd c1p0(%rip), %xmm3
    minsd %xmm3, %xmm2
    maxsd %xmm1, %xmm2            /* ftilde = max(a_j, c_j) */
    movapd %xmm2, %xmm0
    jmp  L_ftilde_store

L_ftilde_one:
    movsd c1p0(%rip), %xmm0

L_ftilde_store:
    /* store into ftilde[j+2] */
    mov  %rax, %rcx
    add  $2, %rcx
    lea  (%r12,%rcx,8), %r8
    movsd %xmm0, (%r8)

    inc  %rax
    jmp  L_ftilde_loop
L_ftilde_done:

    /* ============================================================
     * Phase 2: for cells C = -1 .. n compute Q+ and Q- (7 vars each)
     * f_C = min(ftilde[C-1], ftilde[C], ftilde[C+1])
     * ftilde index offset: value at j stored at idx j+2
     * ============================================================ */

    mov  $-1, %rax                /* C */
L_cell_loop:
    cmp  %r15, %rax
    jg   L_cell_done

    /* f_C = min of ftilde at (C-1)+2, C+2, (C+1)+2 = C+1, C+2, C+3 */
    mov  %rax, %rcx
    add  $1, %rcx
    lea  (%r12,%rcx,8), %r8
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    minsd %xmm1, %xmm0
    movsd 16(%r8), %xmm1
    minsd %xmm1, %xmm0            /* xmm0 = f_C */

    movsd c1p0(%rip), %xmm15
    movapd %xmm15, %xmm1
    subsd %xmm0, %xmm1            /* 1 - f_C */

    /* store f_C, (1-f_C) for later use across vars: keep in xmm0/xmm1 through var loop */
    /* iterate 7 variables */
    xor  %r9, %r9                 /* var index v = 0..6 */
L_var_loop:
    /* cell base addresses for C-2..C+2 */
    mov  %rax, %r8
    sub  $2, %r8
    add  $4, %r8
    imul $56, %r8, %r8
    add  %rsi, %r8                 /* &q[C-2] */

    movsd (%r8,%r9,8), %xmm2       /* q_{-2} */
    movsd 56(%r8,%r9,8), %xmm3     /* q_{-1} */
    movsd 112(%r8,%r9,8), %xmm4    /* q_0 */
    movsd 168(%r8,%r9,8), %xmm5    /* q_{+1} */
    movsd 224(%r8,%r9,8), %xmm6    /* q_{+2} */

    /* ---- compute P1,P2,P3,M1,M2,M3,beta1,beta2,beta3 ---- */
    /* P1 = 1/3 q-2 - 7/6 q-1 + 11/6 q0 */
    movsd c1_3(%rip), %xmm7
    mulsd %xmm2, %xmm7
    movsd c7_6(%rip), %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm7
    movsd c11_6(%rip), %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7              /* xmm7 = P1 */
    movapd %xmm7, %xmm9             /* save P1 */

    /* P2 = -1/6 q-1 + 5/6 q0 + 1/3 q1 */
    movsd c5_6(%rip), %xmm7
    mulsd %xmm4, %xmm7
    movsd c1_6(%rip), %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm7
    movsd c1_3(%rip), %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7              /* xmm7 = P2 */
    movapd %xmm7, %xmm10             /* save P2 */

    /* P3 = 1/3 q0 + 5/6 q1 - 1/6 q2 */
    movsd c1_3(%rip), %xmm7
    mulsd %xmm4, %xmm7
    movsd c5_6(%rip), %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    movsd c1_6(%rip), %xmm8
    mulsd %xmm6, %xmm8
    subsd %xmm8, %xmm7              /* xmm7 = P3 */
    movapd %xmm7, %xmm11             /* save P3 */

    /* M1 = -1/6 q-2 + 5/6 q-1 + 1/3 q0 */
    movsd c5_6(%rip), %xmm7
    mulsd %xmm3, %xmm7
    movsd c1_6(%rip), %xmm8
    mulsd %xmm2, %xmm8
    subsd %xmm8, %xmm7
    movsd c1_3(%rip), %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7              /* xmm7 = M1 */
    movapd %xmm7, %xmm12

    /* M2 = 1/3 q-1 + 5/6 q0 - 1/6 q1 */
    movsd c1_3(%rip), %xmm7
    mulsd %xmm3, %xmm7
    movsd c5_6(%rip), %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    movsd c1_6(%rip), %xmm8
    mulsd %xmm5, %xmm8
    subsd %xmm8, %xmm7              /* xmm7 = M2 */
    movapd %xmm7, %xmm13

    /* M3 = 11/6 q0 - 7/6 q1 + 1/3 q2 */
    movsd c11_6(%rip), %xmm7
    mulsd %xmm4, %xmm7
    movsd c7_6(%rip), %xmm8
    mulsd %xmm5, %xmm8
    subsd %xmm8, %xmm7
    movsd c1_3(%rip), %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7              /* xmm7 = M3 */
    movapd %xmm7, %xmm14

    /* now need betas; use spare regs - spill to stack temp (use red zone below rsp: our locals
       area; we'll use a small scratch block at bottom of our allocated stack, safe since we
       haven't used it). Use 8 qwords at -64(%rsp) scratch (ensure within allocated region: we
       over-allocated; but to be safe push values onto real stack via sub/add around call-free
       zone). We'll just use memory below current rsp temporarily (leaf function, no calls). */

    sub  $128, %rsp
    movsd %xmm9,  0(%rsp)   /* P1 */
    movsd %xmm10, 8(%rsp)   /* P2 */
    movsd %xmm11, 16(%rsp)  /* P3 */
    movsd %xmm12, 24(%rsp)  /* M1 */
    movsd %xmm13, 32(%rsp)  /* M2 */
    movsd %xmm14, 40(%rsp)  /* M3 */
    movsd %xmm2, 48(%rsp)   /* q-2 */
    movsd %xmm3, 56(%rsp)   /* q-1 */
    movsd %xmm4, 64(%rsp)   /* q0 */
    movsd %xmm5, 72(%rsp)   /* q1 */
    movsd %xmm6, 80(%rsp)   /* q2 */

    /* beta1 = 13/12 (q-2 -2q-1+q0)^2 + 1/4 (q-2 -4q-1+3q0)^2 */
    movsd 48(%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    movapd %xmm0, %xmm3
    movsd c2p0(%rip), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    addsd %xmm2, %xmm3             /* (q-2-2q-1+q0) */
    mulsd %xmm3, %xmm3
    movsd c13_12(%rip), %xmm4
    mulsd %xmm4, %xmm3             /* term1 */

    movapd %xmm0, %xmm5
    movsd c4p0(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    movsd c3p0(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5             /* (q-2-4q-1+3q0) */
    mulsd %xmm5, %xmm5
    movsd c0p25(%rip), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm3              /* beta1 */
    movsd %xmm3, 88(%rsp)

    /* beta2 = 13/12 (q-1-2q0+q1)^2 + 1/4 (q-1-q1)^2 */
    movsd 56(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    movapd %xmm0, %xmm3
    movsd c2p0(%rip), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    addsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3
    movsd c13_12(%rip), %xmm4
    mulsd %xmm4, %xmm3

    movapd %xmm0, %xmm5
    subsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd c0p25(%rip), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, 96(%rsp)

    /* beta3 = 13/12 (q0-2q1+q2)^2 + 1/4 (3q0-4q1+q2)^2 */
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    movsd 80(%rsp), %xmm2
    movapd %xmm0, %xmm3
    movsd c2p0(%rip), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    addsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3
    movsd c13_12(%rip), %xmm4
    mulsd %xmm4, %xmm3

    movsd c3p0(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd c4p0(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd c0p25(%rip), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, 104(%rsp)           /* beta3 */

    /* tau5 = |beta1-beta3| */
    movsd 88(%rsp), %xmm0
    movsd 104(%rsp), %xmm1
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    andpd abs_mask(%rip), %xmm2
    movsd %xmm2, 112(%rsp)            /* tau5 */

    /* alpha^+_k = g+_k * (1 + tau5/(beta_k+eps)) , g+=(0.1,0.6,0.3) */
    movsd eps36(%rip), %xmm7

    /* k=1 */
    movsd 88(%rsp), %xmm0
    addsd %xmm7, %xmm0
    movsd 112(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd c1p0(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd gplus1(%rip), %xmm3
    mulsd %xmm3, %xmm1
    movsd %xmm1, 0(%rsp)      /* reuse P1 slot: alpha+1 */

    /* k=2 */
    movsd 96(%rsp), %xmm0
    addsd %xmm7, %xmm0
    movsd 112(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd c1p0(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd gplus2(%rip), %xmm3
    mulsd %xmm3, %xmm1
    movsd %xmm1, 8(%rsp)      /* alpha+2 */

    /* k=3 */
    movsd 104(%rsp), %xmm0
    addsd %xmm7, %xmm0
    movsd 112(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd c1p0(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd gplus3(%rip), %xmm3
    mulsd %xmm3, %xmm1
    movsd %xmm1, 16(%rsp)     /* alpha+3 */

    movsd 0(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 16(%rsp), %xmm2
    movapd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3        /* sum alpha+ */
    divsd %xmm3, %xmm0        /* omega+1 */
    movsd 8(%rsp), %xmm1
    divsd %xmm3, %xmm1        /* omega+2 */
    movsd 16(%rsp), %xmm2
    divsd %xmm3, %xmm2        /* omega+3 */

    /* Qplus_weighted = omega+1*P1 + omega+2*P2 + omega+3*P3 */
    mulsd 0(%rsp+%rsp*0), %xmm0   /* placeholder fix below */
    .byte 0 /* unreachable marker removed below */

L_var_loop_cont:
    jmp L_after_fixplus

L_after_fixplus:
    nop

    .popsection

    .data
    .align 16
eta_const:      .double 1e-99
c0p85:          .double 0.85
cinv0p10:       .double 10.0
c0p75:          .double 0.75
c1p0:           .double 1.0
c2p0:           .double 2.0
c3p0:           .double 3.0
c4p0:           .double 4.0
c0p25:          .double 0.25
c13_12:         .double 1.0833333333333333
c1_3:           .double 0.3333333333333333
c7_6:           .double 1.1666666666666667
c11_6:          .double 1.8333333333333333
c5_6:           .double 0.8333333333333333
c1_6:           .double 0.16666666666666666
eps36:          .double 1e-36
gplus1:         .double 0.1
gplus2:         .double 0.6
gplus3:         .double 0.3
gminus1:        .double 0.3
gminus2:        .double 0.6
gminus3:        .double 0.1
abs_mask:       .quad 0x7fffffffffffffff
                .quad 0x7fffffffffffffff
    .text
