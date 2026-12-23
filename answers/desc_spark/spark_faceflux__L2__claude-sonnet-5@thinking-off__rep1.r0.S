/* spark_faceflux: x86-64 SysV AT&T assembly implementation
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 */
    .text
    .globl spark_faceflux
    .type spark_faceflux,@function

/* stack frame layout (locals), rbp-based */
/* We will store arguments into stack slots for easy access across calls to
 * local helper code (we inline everything, no function calls).
 */

#define ARG_N      -8
#define ARG_Q      -16
#define ARG_SHOCK  -24
#define ARG_HYBRID -32
#define ARG_TINY   -40
#define ARG_SMALLD -48
#define ARG_SMALLP -56
#define ARG_CVISC  -64
#define ARG_FLUX   -72

/* per-cell reconstructed arrays for Qplus, Qminus (7 vars each), indexed by
 * cell C from -1..n -> store at index C+1, size n+2 each, 7 doubles per cell.
 * We allocate dynamically on stack via alloca-like rsp adjustment.
 */

/* local temp offsets (fixed, below saved area) */
#define LOC_FFLAT   -80   /* pointer to f[] array (flatten), size n+2, double */
#define LOC_QP      -88   /* pointer to Qplus array */
#define LOC_QM      -96   /* pointer to Qminus array */
#define LOC_I       -104  /* loop var */
#define LOC_TMP1    -112
#define LOC_TMP2    -120
#define LOC_TMP3    -128

    .align 16
spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    /* reserve space for locals */
    sub     $256, %rsp

    /* save integer/pointer args */
    mov     %rdi, ARG_N(%rbp)
    mov     %rsi, ARG_Q(%rbp)
    mov     %rdx, ARG_SHOCK(%rbp)
    mov     %rcx, ARG_HYBRID(%rbp)
    /* xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc */
    movsd   %xmm0, ARG_TINY(%rbp)
    movsd   %xmm1, ARG_SMALLD(%rbp)
    movsd   %xmm2, ARG_SMALLP(%rbp)
    movsd   %xmm3, ARG_CVISC(%rbp)
    mov     %r8, ARG_FLUX(%rbp)

    mov     ARG_N(%rbp), %r15      /* n */

    /* allocate f[] array: size n+2 doubles, for cells -1..n -> idx 0..n+1 */
    lea     2(%r15), %rax
    shl     $3, %rax
    add     $31, %rax
    and     $~15, %rax
    sub     %rax, %rsp
    mov     %rsp, LOC_FFLAT(%rbp)

    /* allocate Qplus, Qminus: size (n+2)*7 doubles each, for cells -1..n */
    lea     2(%r15), %rax
    imul    $7, %rax
    shl     $3, %rax
    add     $31, %rax
    and     $~15, %rax
    sub     %rax, %rsp
    mov     %rsp, LOC_QP(%rbp)

    lea     2(%r15), %rax
    imul    $7, %rax
    shl     $3, %rax
    add     $31, %rax
    and     $~15, %rax
    sub     %rax, %rsp
    mov     %rsp, LOC_QM(%rbp)

    /* ===================== Flattening pass =====================
     * Compute f_C for C = -1 .. n.
     * For each C, compute f~_j for j = C-1, C, C+1, then f_C = min of these.
     * To avoid recompute, we compute f~_j for j = -2 .. n+1 directly using
     * formula, store in a temp array ftil[], then f_C = min(ftil[C-1..C+1]).
     */

    /* allocate ftil array: j ranges -2..n+1, size n+4 doubles */
    lea     4(%r15), %rax
    shl     $3, %rax
    add     $31, %rax
    and     $~15, %rax
    sub     %rax, %rsp
    mov     %rsp, LOC_TMP1(%rbp)   /* reuse LOC_TMP1 as ftil base pointer */

    /* q pointer base */
    mov     ARG_Q(%rbp), %r14

    /* loop j = -2 .. n+1 */
    mov     $-2, %r12
.Lftil_loop:
    cmp     %r15, %r12
    jg      .Lftil_done
    /* check j <= n+1 */
    mov     %r15, %rax
    add     $1, %rax
    cmp     %rax, %r12
    jg      .Lftil_done

    /* compute addresses for cell j-2, j-1, j, j+1, j+2 pressure (index 4),
       velocity (index1), gamma(index5) */
    mov     %r12, %rax
    add     $4, %rax          /* j+4 = base index */
    imul    $7, %rax, %rax
    lea     (%r14,%rax,8), %rbx   /* pointer to cell j, var0 */

    /* pressure of j-1, j+1 : offset -7*8+4*8=-24, +7*8+4*8=88 from rbx? compute via index */
    /* we'll just compute addresses directly with scale */
    /* cell j+k pointer = r14 + 8*7*(j+4+k) = rbx + 56*k */
    movsd   32(%rbx), %xmm0        /* p_j (offset 4*8=32) */
    movsd   56*1+32(%rbx), %xmm1   /* p_{j+1} */
    movsd   -56*1+32(%rbx), %xmm2  /* p_{j-1} */
    movsd   56*2+32(%rbx), %xmm3   /* p_{j+2} */
    movsd   -56*2+32(%rbx), %xmm4  /* p_{j-2} */

    /* Delta p_j = |p_{j+1}-p_{j-1}| */
    movsd   %xmm1, %xmm5
    subsd   %xmm2, %xmm5
    movsd   %xmm5, %xmm6
    andpd   .Labsmask(%rip), %xmm6   /* |..| */
    /* Delta p stored in xmm6 */

    /* |p_{j+2}-p_{j-2}| */
    movsd   %xmm3, %xmm7
    subsd   %xmm4, %xmm7
    andpd   .Labsmask(%rip), %xmm7

    /* eta = 1e-99 */
    movsd   .Leta(%rip), %xmm8
    maxsd   %xmm8, %xmm7      /* max(eta, |p2-p-2|) */

    movsd   %xmm6, %xmm9      /* Delta p */
    divsd   %xmm7, %xmm9      /* b_j */

    /* Z_j = Delta p_j / (gamma_j p_j) */
    movsd   40(%rbx), %xmm10  /* gamma_j: offset 5*8=40 */
    mulsd   %xmm0, %xmm10     /* gamma_j * p_j */
    movsd   %xmm6, %xmm11
    divsd   %xmm10, %xmm11    /* Z_j */

    /* a_j = max(0, min(1, (0.85-b_j)/(0.85-0.75))) */
    movsd   .Lc085(%rip), %xmm12
    subsd   %xmm9, %xmm12     /* 0.85 - b_j */
    mulsd   .Linv010(%rip), %xmm12  /* /0.10 */
    minsd   .Lone(%rip), %xmm12
    maxsd   .Lzero(%rip), %xmm12    /* a_j in xmm12 */

    /* (0.75 - Z_j)/(0.75-0.25) = (0.75-Z_j)/0.5 */
    movsd   .Lc075(%rip), %xmm13
    subsd   %xmm11, %xmm13
    mulsd   .Linv050(%rip), %xmm13
    minsd   .Lone(%rip), %xmm13
    /* f~ candidate = max(a_j, that) */
    maxsd   %xmm12, %xmm13     /* xmm13 = f~ if condition true */

    /* condition: u_{j+1} < u_{j-1} */
    movsd   56*1+8(%rbx), %xmm14   /* u_{j+1}, offset var1=8 */
    movsd   -56*1+8(%rbx), %xmm15  /* u_{j-1} */
    comisd  %xmm15, %xmm14
    jb      .Lftil_usecond
    /* else f~=1 */
    movsd   .Lone(%rip), %xmm13
.Lftil_usecond:
    /* store ftil[j] */
    mov     LOC_TMP1(%rbp), %rax
    mov     %r12, %rcx
    add     $2, %rcx
    lea     (%rax,%rcx,8), %rax
    movsd   %xmm13, (%rax)

    inc     %r12
    jmp     .Lftil_loop
.Lftil_done:

    /* Now compute f_C = min(ftil[C-1], ftil[C], ftil[C+1]) for C=-1..n */
    mov     $-1, %r12
.Lfc_loop:
    cmp     %r15, %r12
    jg      .Lfc_done

    mov     LOC_TMP1(%rbp), %rax
    mov     %r12, %rcx
    add     $1, %rcx            /* idx for C-1: (C-1)+2 = C+1 */
    lea     (%rax,%rcx,8), %rdx
    movsd   (%rdx), %xmm0

    mov     %r12, %rcx
    add     $2, %rcx            /* idx for C: C+2 */
    lea     (%rax,%rcx,8), %rdx
    movsd   (%rdx), %xmm1
    minsd   %xmm1, %xmm0

    mov     %r12, %rcx
    add     $3, %rcx            /* idx for C+1: C+3 */
    lea     (%rax,%rcx,8), %rdx
    movsd   (%rdx), %xmm1
    minsd   %xmm1, %xmm0

    mov     LOC_FFLAT(%rbp), %rax
    mov     %r12, %rcx
    add     $1, %rcx            /* f array idx: C+1 */
    lea     (%rax,%rcx,8), %rdx
    movsd   %xmm0, (%rdx)

    inc     %r12
    jmp     .Lfc_loop
.Lfc_done:

    /* free ftil temp */
    lea     4(%r15), %rax
    shl     $3, %rax
    add     $31, %rax
    and     $~15, %rax
    add     %rax, %rsp

    /* ===================== Reconstruction pass =====================
     * For each cell C = -1..n and each variable v=0..6, compute P1,P2,P3 (plus)
     * and M1,M2,M3 (minus), betas, weights, combine with f_C, then monotonicity
     * check, store into QP[C+1][v], QM[C+1][v].
     */
    mov     $-1, %r12   /* C */
.Lrecon_loop:
    cmp     %r15, %r12
    jg      .Lrecon_done

    /* load f_C */
    mov     LOC_FFLAT(%rbp), %rax
    mov     %r12, %rcx
    add     $1, %rcx
    lea     (%rax,%rcx,8), %rax
    movsd   (%rax), %xmm15      /* f_C, keep in xmm15 across var loop */

    xor     %r13, %r13          /* var index v = 0..6 */
.Lrecon_var_loop:
    cmp     $7, %r13
    jge     .Lrecon_var_done

    /* compute cell index base pointer for C (var v): addr = q + 8*(7*(C+4)+v) */
    mov     %r12, %rax
    add     $4, %rax
    imul    $7, %rax, %rax
    add     %r13, %rax
    lea     (%r14,%rax,8), %rbx  /* pointer to q_0 for this var; q_{-2}=rbx-2*56, etc.
                                     but variable stride between cells is 56 bytes (7 doubles) */
    /* load q_{-2}, q_{-1}, q_0, q_1, q_2 */
    movsd   -112(%rbx), %xmm0    /* q_{-2}: -2*56=-112 */
    movsd   -56(%rbx), %xmm1     /* q_{-1} */
    movsd   (%rbx), %xmm2        /* q_0 */
    movsd   56(%rbx), %xmm3      /* q_1 */
    movsd   112(%rbx), %xmm4     /* q_2 */

    /* P1 = 1/3 q-2 - 7/6 q-1 + 11/6 q0 */
    movsd   %xmm0, %xmm5
    mulsd   .Lthird(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .Lm76(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .L116(%rip), %xmm6
    addsd   %xmm6, %xmm5        /* P1 in xmm5 */

    /* P2 = -1/6 q-1 + 5/6 q0 + 1/3 q1 */
    movsd   %xmm1, %xmm6
    mulsd   .Lm16(%rip), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .L56(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lthird(%rip), %xmm7
    addsd   %xmm7, %xmm6         /* P2 in xmm6 */

    /* P3 = 1/3 q0 + 5/6 q1 - 1/6 q2 */
    movsd   %xmm2, %xmm7
    mulsd   .Lthird(%rip), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   .L56(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm4, %xmm8
    mulsd   .Lm16(%rip), %xmm8
    addsd   %xmm8, %xmm7          /* P3 in xmm7 */

    /* M1 = -1/6 q-2 + 5/6 q-1 + 1/3 q0 */
    movsd   %xmm0, %xmm8
    mulsd   .Lm16(%rip), %xmm8
    movsd   %xmm1, %xmm9
    mulsd   .L56(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   .Lthird(%rip), %xmm9
    addsd   %xmm9, %xmm8          /* M1 in xmm8 */

    /* M2 = 1/3 q-1 + 5/6 q0 - 1/6 q1 */
    movsd   %xmm1, %xmm9
    mulsd   .Lthird(%rip), %xmm9
    movsd   %xmm2, %xmm10
    mulsd   .L56(%rip), %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm3, %xmm10
    mulsd   .Lm16(%rip), %xmm10
    addsd   %xmm10, %xmm9          /* M2 in xmm9 */

    /* M3 = 11/6 q0 - 7/6 q1 + 1/3 q2 */
    movsd   %xmm2, %xmm10
    mulsd   .L116(%rip), %xmm10
    movsd   %xmm3, %xmm11
    mulsd   .Lm76(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm4, %xmm11
    mulsd   .Lthird(%rip), %xmm11
    addsd   %xmm11, %xmm10          /* M3 in xmm10 */

    /* beta1 = 13/12 (q-2 -2q-1+q0)^2 + 1/4 (q-2 -4q-1+3q0)^2 */
    movsd   %xmm0, %xmm11
    subsd   %xmm1, %xmm11
    subsd   %xmm1, %xmm11
    addsd   %xmm2, %xmm11
    mulsd   %xmm11, %xmm11
    mulsd   .L1312(%rip), %xmm11

    movsd   %xmm0, %xmm12
    movsd   %xmm1, %xmm13
    mulsd   .Lfour(%rip), %xmm13
    subsd   %xmm13, %xmm12
    movsd   %xmm2, %xmm13
    mulsd   .Lthree(%rip), %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm12, %xmm12
    mulsd   .Lquarter(%rip), %xmm12
    addsd   %xmm12, %xmm11            /* beta1 in xmm11 */

    /* beta2 = 13/12 (q-1-2q0+q1)^2 + 1/4(q-1-q1)^2 */
    movsd   %xmm1, %xmm12
    subsd   %xmm2, %xmm12
    subsd   %xmm2, %xmm12
    addsd   %xmm3, %xmm12
    mulsd   %xmm12, %xmm12
    mulsd   .L1312(%rip), %xmm12

    movsd   %xmm1, %xmm13
    subsd   %xmm3, %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   .Lquarter(%rip), %xmm13
    addsd   %xmm13, %xmm12             /* beta2 in xmm12 */

    /* beta3 = 13/12(q0-2q1+q2)^2 + 1/4(3q0-4q1+q2)^2 */
    movsd   %xmm2, %xmm13
    subsd   %xmm3, %xmm13
    subsd   %xmm3, %xmm13
    addsd   %xmm4, %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   .L1312(%rip), %xmm13

    movsd   %xmm2, %xmm14
    mulsd   .Lthree(%rip), %xmm14
    movsd   %xmm3, %xmm0
    mulsd   .Lfour(%rip), %xmm0
    subsd   %xmm0, %xmm14
    addsd   %xmm4, %xmm14
    mulsd   %xmm14, %xmm14
    mulsd   .Lquarter(%rip), %xmm14
    addsd   %xmm14, %xmm13              /* beta3 in xmm13 */

    /* tau5 = |beta1-beta3| */
    movsd   %xmm11, %xmm0
    subsd   %xmm13, %xmm0
    andpd   .Labsmask(%rip), %xmm0      /* tau5 in xmm0 */

    /* alpha+_k = g+_k (1 + tau5/(beta_k+eps)); g+ = (0.1,0.6,0.3) */
    /* beta1 -> xmm11, beta2->xmm12, beta3->xmm13 */
    movsd   .Leps36(%rip), %xmm1
    movsd   %xmm11, %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm0, %xmm3
    divsd   %xmm2, %xmm3
    addsd   .Lone(%rip), %xmm3
    mulsd   .Lgp1(%rip), %xmm3           /* alphaP1 */

    movsd   %xmm12, %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm0, %xmm4
    divsd   %xmm2, %xmm4
    addsd   .Lone(%rip), %xmm4
    mulsd   .Lgp2(%rip), %xmm4            /* alphaP2 */

    movsd   %xmm13, %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm0, %xmm2
    movsd   %xmm13, %xmm14
    addsd   .Leps36(%rip), %xmm14
    divsd   %xmm14, %xmm2
    addsd   .Lone(%rip), %xmm2
    mulsd   .Lgp3(%rip), %xmm2             /* alphaP3 */

    /* sum */
    movsd   %xmm3, %xmm14
    addsd   %xmm4, %xmm14
    addsd   %xmm2, %xmm14                   /* sumP */

    /* omega */
    divsd   %xmm14, %xmm3    /* omegaP1 */
    divsd   %xmm14, %xmm4    /* omegaP2 */
    divsd   %xmm14, %xmm2    /* omegaP3 */

    /* Qplus combo = omegaP1*P1+omegaP2*P2+omegaP3*P3 */
    mulsd   %xmm5, %xmm3
    mulsd   %xmm6, %xmm4
    mulsd   %xmm7, %xmm2
    addsd   %xmm4, %xmm3
    addsd   %xmm2, %xmm3                    /* sum in xmm3 */

    /* now compute alpha-_k with g- = (0.3,0.6,0.1) */
    movsd   %xmm11, %xmm4
    addsd   %xmm1, %xmm4
    movsd   %xmm0, %xmm14
    divsd   %xmm4, %xmm14
    addsd   .Lone(%rip), %xmm14
    mulsd   .Lgm1(%rip), %xmm14             /* alphaM1 */

    movsd   %xmm12, %xmm4
    addsd   %xmm1, %xmm4
    movsd   %xmm0, %xmm2
    divsd   %xmm4, %xmm2
    addsd   .Lone(%rip), %xmm2
    mulsd   .Lgm2(%rip), %xmm2               /* alphaM2 */

    movsd   %xmm13, %xmm4
    addsd   %xmm1, %xmm4
    movsd   %xmm0, %xmm1
    divsd   %xmm4, %xmm1
    addsd   .Lone(%rip), %xmm1
    mulsd   .Lgm3(%rip), %xmm1               /* alphaM3 */

    movsd   %xmm14, %xmm4
    addsd   %xmm2, %xmm4
    addsd   %xmm1, %xmm4                      /* sumM */

    divsd   %xmm4, %xmm14
    divsd   %xmm4, %xmm2
    divsd   %xmm4, %xmm1

    mulsd   %xmm8, %xmm14
    mulsd   %xmm9, %xmm2
    mulsd   %xmm10, %xmm1
    addsd   %xmm2, %xmm14
    addsd   %xmm1, %xmm14                     /* Qminus combo sum in xmm14 */

    /* reload q0 (was clobbered) */
    movsd   (%rbx), %xmm15_SAVE
    .ifdef UNUSED
    .endif
    movsd   (%rbx), %xmm0                     /* q0 fresh */
    /* f_C stored in xmm15, need to protect it: not clobbered above, good */

    /* Qp = f*combo + (1-f)*q0 */
    movsd   %xmm3, %xmm1
    mulsd   %xmm15, %xmm1
    movsd   .Lone(%rip), %xmm2
    subsd   %xmm15, %xmm2
    movsd   %xmm0, %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm1                      /* Qp in xmm1 */

    /* Qm = f*comboM + (1-f)*q0 */
    movsd   %xmm14, %xmm5
    mulsd   %xmm15, %xmm5
    movsd   %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5                      /* Qm in xmm5 */

    /* monotonicity: if (Qp-q0)*(q0-Qm) <= 0 then both = q0 */
    movsd   %xmm1, %xmm6
    subsd   %xmm0, %xmm6
    movsd   %xmm0, %xmm7
    subsd   %xmm5, %xmm7
    mulsd   %xmm7, %xmm6
    xorpd   %xmm7, %xmm7
    comisd  %xmm7, %xmm6
    ja      .Lmono_ok
    movsd   %xmm0, %xmm1
    movsd   %xmm0, %xmm5
.Lmono_ok:

    /* store into QP[C+1][v], QM[C+1][v] */
    mov     LOC_QP(%rbp), %rax
    mov     %r12, %rcx
    add     $1, %rcx
    imul    $7, %rcx, %rcx
    add     %r13, %rcx
    lea     (%rax,%rcx,8), %rdx
    movsd   %xmm1, (%rdx)

    mov     LOC_QM(%rbp), %rax
    lea     (%rax,%rcx,8), %rdx
    movsd   %xmm5, (%rdx)

    inc     %r13
    jmp     .Lrecon_var_loop
.Lrecon_var_done:

    inc     %r12
    jmp     .Lrecon_loop
.Lrecon_done:

    /* ===================== Face flux pass =====================
     * For f = 0..n: A = f-1, B = f.
     * V_L = Qplus[A] (array of 7), V_R = Qminus[B].
     */
    mov     ARG_HYBRID(%rbp), %rbx    /* keep hybrid flag */
    mov     ARG_SHOCK(%rbp), %r11     /* shock pointer base, shock[i+1] for cell i */

    xor     %r12, %r12   /* f = 0..n */
.Lface_loop:
    cmp     %r15, %r12
    jg      .Lface_done

    mov     %r12, %rax
    dec     %rax          /* A = f-1 */
    mov     %r12, %rcx     /* B = f */

    /* pointers into QP for A, QM for B */
    mov     LOC_QP(%rbp), %rdx
    lea     1(%rax), %r8
    imul    $7, %r8, %r8
    lea     (%rdx,%r8,8), %r9   /* VL pointer (7 doubles) */

    mov     LOC_QM(%rbp), %rdx
    lea     1(%rcx), %r8
    imul    $7, %r8, %r8
    lea     (%rdx,%r8,8), %r10  /* VR pointer */

    /* load VL: rho,u,v,w,p,gamma,eps */
    movsd   0(%r9), %xmm0    /* rhoL */
    movsd   8(%r9), %xmm1    /* uL */
    movsd   16(%r9), %xmm2   /* vL */
    movsd   24(%r9), %xmm3   /* wL */
    movsd   32(%r9), %xmm4   /* pL */
    movsd   40(%r9), %xmm5   /* gammaL */
    movsd   48(%r9), %xmm6   /* epsL */

    movsd   0(%r10), %xmm7   /* rhoR */
    movsd   8(%r10), %xmm8   /* uR */
    movsd   16(%r10), %xmm9  /* vR */
    movsd   24(%r10), %xmm10 /* wR */
    movsd   32(%r10), %xmm11 /* pR */
    movsd   40(%r10), %xmm12 /* gammaR */
    movsd   48(%r10), %xmm13 /* epsR */

    /* clamp rho,p to mins */
    movsd   ARG_SMALLD(%rbp), %xmm14
    maxsd   %xmm14, %xmm0
    maxsd   %xmm14, %xmm7
    movsd   ARG_SMALLP(%rbp), %xmm14
    maxsd   %xmm14, %xmm4
    maxsd   %xmm14, %xmm11

    /* store state on stack temp area for scratch use: use LOC_TMP1.. offsets but
       they're only 8 bytes; allocate bigger local area via rsp below rbp-256.
       We'll just use extra stack space further down (we have 256 reserved). */

    /* tau = tiny */
    movsd   ARG_TINY(%rbp), %xmm15

    /* check (0<rhoL<tau) or (0<pL<tau) or (0<rhoR<tau) or (0<pR<tau) */
    xor     %r13, %r13        /* flag zero-flux = 0 */

    xorpd   %xmm14, %xmm14
    comisd  %xmm14, %xmm0
    jbe     .Lskip_rl
    comisd  %xmm15, %xmm0
    jae     .Lskip_rl
    mov     $1, %r13
.Lskip_rl:
    comisd  %xmm14, %xmm4
    jbe     .Lskip_pl
    comisd  %xmm15, %xmm4
    jae     .Lskip_pl
    mov     $1, %r13
.Lskip_pl:
    comisd  %xmm14, %xmm7
    jbe     .Lskip_rr
    comisd  %xmm15, %xmm7
    jae     .Lskip_rr
    mov     $1, %r13
.Lskip_rr:
    comisd  %xmm14, %xmm11
    jbe     .Lskip_pr
    comisd  %xmm15, %xmm11
    jae     .Lskip_pr
    mov     $1, %r13
.Lskip_pr:

    /* flux output pointer */
    mov     ARG_FLUX(%rbp), %rdx
    lea     (%r12,%r12,4), %rax    /* 5*f */
    lea     (%rdx,%rax,8), %r14    /* flux ptr for this face; careful r14 used earlier for q base!
                                       we must not clobber global q pointer r14 before we're done
                                       using it in this loop. Since reconstruction pass finished,
                                       r14 is free to reuse here. */

    test    %r13, %r13
    jnz     .Lzero_flux

    /* Full Riemann solve */
    /* aL2 = gammaL*pL/rhoL, cL = sqrt */
    movsd   %xmm5, %xmm14
    mulsd   %xmm4, %xmm14
    divsd   %xmm0, %xmm14
    sqrtsd  %xmm14, %xmm14      /* cL */

    movsd   %xmm12, %xmm15b_dummy
    .ifdef UNUSED2
    .endif
    /* aR2 = gammaR*pR/rhoR, cR = sqrt */
    movsd   %xmm12, %xmm15
    mulsd   %xmm11, %xmm15
    divsd   %xmm7, %xmm15
    sqrtsd  %xmm15, %xmm15      /* cR, but xmm15 was tau: tau no longer needed now */

    /* SL = min(uL-cL, uR-cR) */
    movsd   %xmm1, %xmm0        /* NOTE: xmm0 was rhoL! Need to preserve it. Save rho's first. */
    jmp     .Lriemann_core

.Lzero_flux:
    /* F^R = 0, still may add viscosity later */
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   %xmm0, 8(%r14)
    movsd   %xmm0, 16(%r14)
    movsd   %xmm0, 24(%r14)
    movsd   %xmm0, 32(%r14)
    jmp     .Lvisc_stage

.Lriemann_core:
    /* We need rhoL,uL,vL,wL,pL,gammaL,epsL and rhoR,...  Let's reload from memory
       pointers r9,r10 fresh to avoid register pressure issues. */
    movsd   0(%r9), %xmm0    /* rhoL */
    movsd   8(%r9), %xmm1    /* uL */
    movsd   16(%r9), %xmm2   /* vL */
    movsd   24(%r9), %xmm3   /* wL */
    movsd   32(%r9), %xmm4   /* pL */
    movsd   40(%r9), %xmm5   /* gammaL */
    movsd   48(%r9), %xmm6   /* epsL */
    movsd   ARG_SMALLD(%rbp), %xmm15
    maxsd   %xmm15, %xmm0
    movsd   ARG_SMALLP(%rbp), %xmm15
    maxsd   %xmm15, %xmm4

    movsd   0(%r10), %xmm7
    movsd   8(%r10), %xmm8
    movsd   16(%r10), %xmm9
    movsd   24(%r10), %xmm10
    movsd   32(%r10), %xmm11
    movsd   40(%r10), %xmm12
    movsd   48(%r10), %xmm13
    movsd   ARG_SMALLD(%rbp), %xmm15
    maxsd   %xmm15, %xmm7
    movsd   ARG_SMALLP(%rbp), %xmm15
    maxsd   %xmm15, %xmm11

    /* cL */
    movsd   %xmm5, %xmm14
    mulsd   %xmm4, %xmm14
    divsd   %xmm0, %xmm14
    sqrtsd  %xmm14, %xmm14    /* cL */
    /* cR */
    movsd   %xmm12, %xmm15
    mulsd   %xmm11, %xmm15
    divsd   %xmm7, %xmm15
    sqrtsd  %xmm15, %xmm15    /* cR */

    /* store cL,cR to stack (we need more regs) */
    sub     $16, %rsp
    movsd   %xmm14, 0(%rsp)   /* cL */
    movsd   %xmm15, 8(%rsp)   /* cR */

    movsd   %xmm1, %xmm14
    subsd   0(%rsp), %xmm14   /* uL-cL */
    movsd   %xmm8, %xmm15
    subsd   8(%rsp), %xmm15   /* uR-cR */
    minsd   %xmm15, %xmm14    /* SL */
    sub     $16, %rsp
    movsd   %xmm14, 0(%rsp)   /* SL at [rsp] */

    movsd   %xmm1, %xmm14
    addsd   8+16(%rsp), %xmm14  /* uL + cL (cL at old [rsp+8] now [rsp+8+16]) */
    movsd   %xmm8, %xmm15
    addsd   0+16(%rsp), %xmm15  /* wait cR is at old[rsp+8] not 0; fix offsets below */
    /* To avoid offset confusion, recompute cleanly: */
    jmp     .Lfix_offsets

.Lfix_offsets:
    /* undo the two pushes, redo carefully */
    add     $32, %rsp

    movsd   %xmm5, %xmm14
    mulsd   %xmm4, %xmm14
    divsd   %xmm0, %xmm14
    sqrtsd  %xmm14, %xmm14      /* cL */
    movsd   %xmm12, %xmm15
    mulsd   %xmm11, %xmm15
    divsd   %xmm7, %xmm15
    sqrtsd  %xmm15, %xmm15      /* cR */

    sub     $32, %rsp
    movsd   %xmm14, 0(%rsp)   /* cL */
    movsd   %xmm15, 8(%rsp)   /* cR */

    movsd   %xmm1, %xmm2b
    .ifdef NEVER
    .endif
    movsd   %xmm1, %xmm14
    subsd   0(%rsp), %xmm14    /* uL - cL */
    movsd   %xmm8, %xmm15
    subsd   8(%rsp), %xmm15    /* uR - cR */
    minsd   %xmm15, %xmm14     /* SL */
    movsd   %xmm14, 16(%rsp)   /* SL */

    movsd   %xmm1, %xmm14
    addsd   0(%rsp), %xmm14    /* uL + cL */
    movsd   %xmm8, %xmm15
    addsd   8(%rsp), %xmm15    /* uR + cR */
    maxsd   %xmm15, %xmm14     /* SR */
    movsd   %xmm14, 24(%rsp)   /* SR */

    /* now reload all primitive vars fresh since many xmm regs reused */
    movsd   0(%r9), %xmm0
    movsd   8(%r9), %xmm1
    movsd   16(%r9), %xmm2
    movsd   24(%r9), %xmm3
    movsd   32(%r9), %xmm4
    movsd   40(%r9), %xmm5
    movsd   48(%r9), %xmm6
    movsd   ARG_SMALLD(%rbp), %xmm14
    maxsd   %xmm14, %xmm0
    movsd   ARG_SMALLP(%rbp), %xmm14
    maxsd   %xmm14, %xmm4

    movsd   0(%r10), %xmm7
    movsd   8(%r10), %xmm8
    movsd   16(%r10), %xmm9
    movsd   24(%r10), %xmm10
    movsd   32(%r10), %xmm11
    movsd   40(%r10), %xmm12
    movsd   48(%r10), %xmm13
    movsd   ARG_SMALLD(%rbp), %xmm14
    maxsd   %xmm14, %xmm7
    movsd   ARG_SMALLP(%rbp), %xmm14
    maxsd   %xmm14, %xmm11

    /* Compute EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + epsL */
    movsd   %xmm1, %xmm14
    mulsd   %xmm1, %xmm14
    movsd   %xmm2, %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm3, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   .Lhalf(%rip), %xmm14
    addsd   %xmm6, %xmm14
    movsd   %xmm14, 32(%rsp)    /* EL */

    movsd   %xmm8, %xmm14
    mulsd   %xmm8, %xmm14
    movsd   %xmm9, %xmm15
    mulsd   %xmm9, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm10, %xmm15
    mulsd   %xmm10, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm7, %xmm14
    mulsd   .Lhalf(%rip), %xmm14
    addsd   %xmm13, %xmm14
    movsd   %xmm14, 40(%rsp)   /* ER */

    /* FL = (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL) */
    movsd   %xmm0, %xmm14
    mulsd   %xmm1, %xmm14
    movsd   %xmm14, 48(%rsp)   /* FL0 = rhoL*uL */
    movsd   %xmm14, %xmm15
    mulsd   %xmm1, %xmm15
    addsd   %xmm4, %xmm15
    movsd   %xmm15, 56(%rsp)   /* FL1 */
    movsd   %xmm14, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   %xmm15, 64(%rsp)   /* FL2 */
    movsd   %xmm14, %xmm15
    mulsd   %xmm3, %xmm15
    movsd   %xmm15, 72(%rsp)   /* FL3 */
    movsd   32(%rsp), %xmm15
    addsd   %xmm4, %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm15, 80(%rsp)   /* FL4 */

    movsd   %xmm7, %xmm14
    mulsd   %xmm8, %xmm14
    movsd   %xmm14, 88(%rsp)   /* FR0 */
    movsd   %xmm14, %xmm15
    mulsd   %xmm8, %xmm15
    addsd   %xmm11, %xmm15
    movsd   %xmm15, 96(%rsp)  /* FR1 */
    movsd   %xmm14, %xmm15
    mulsd   %xmm9, %xmm15
    movsd   %xmm15, 104(%rsp) /* FR2 */
    movsd   %xmm14, %xmm15
    mulsd   %xmm10, %xmm15
    movsd   %xmm15, 112(%rsp) /* FR3 */
    movsd   40(%rsp), %xmm15
    addsd   %xmm11, %xmm15
    mulsd   %xmm8, %xmm15
    movsd   %xmm15, 120(%rsp) /* FR4 */

    /* q* = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) /
            (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd   24(%rsp), %xmm14   /* SR */
    subsd   %xmm8, %xmm14      /* SR-uR */
    movsd   %xmm7, %xmm15
    mulsd   %xmm14, %xmm15      /* rhoR*(SR-uR) */
    movsd   %xmm15, 128(%rsp)  /* denom term R: rhoR*(SR-uR) */
    mulsd   %xmm8, %xmm15       /* rhoR*uR*(SR-uR) numerator part */
    movsd   %xmm15, 136(%rsp)  /* num R */

    movsd   16(%rsp), %xmm14    /* SL */
    subsd   %xmm1, %xmm14       /* SL-uL */
    movsd   %xmm0, %xmm15
    mulsd   %xmm14, %xmm15      /* rhoL*(SL-uL) */
    movsd   %xmm15, 144(%rsp)   /* denom term L */
    mulsd   %xmm1, %xmm15        /* rhoL*uL*(SL-uL) */
    movsd   %xmm15, 152(%rsp)   /* num L */

    movsd   136(%rsp), %xmm14
    subsd   152(%rsp), %xmm14
    addsd   %xmm4, %xmm14
    subsd   %xmm11, %xmm14      /* numerator */

    movsd   128(%rsp), %xmm15
    subsd   144(%rsp), %xmm15   /* denom */
    divsd   %xmm15, %xmm14      /* q* */
    movsd   %xmm14, 160(%rsp)   /* qstar */

    /* NL = SL - uL, NR = SR - uR, DL = SL - qstar, DR = SR - qstar */
    movsd   16(%rsp), %xmm14
    subsd   %xmm1, %xmm14
    movsd   %xmm14, 168(%rsp)  /* NL */
    movsd   24(%rsp), %xmm14
    subsd   %xmm8, %xmm14
    movsd   %xmm14, 176(%rsp)  /* NR */
    movsd   16(%rsp), %xmm14
    subsd   160(%rsp), %xmm14
    movsd   %xmm14, 184(%rsp)  /* DL */
    movsd   24(%rsp), %xmm14
    subsd   160(%rsp), %xmm14
    movsd   %xmm14, 192(%rsp)  /* DR */

    /* p* = rhoL*NL*(qstar-uL) + pL */
    movsd   160(%rsp), %xmm14
    subsd   %xmm1, %xmm14
    mulsd   168(%rsp), %xmm14
    mulsd   %xmm0, %xmm14
    addsd   %xmm4, %xmm14
    movsd   %xmm14, 200(%rsp)   /* pstar */

    /* U*_L: rhoL*NL/DL, (that)*qstar, rhoL*vL*NL/DL, rhoL*wL*NL/DL,
       (EL*NL + pstar*qstar - pL*uL)/DL */
    movsd   %xmm0, %xmm14
    mulsd   168(%rsp), %xmm14
    divsd   184(%rsp), %xmm14    /* rhoL*NL/DL */
    movsd   %xmm14, 208(%rsp)    /* UstarL0 */
    movsd   %xmm14, %xmm15
    mulsd   160(%rsp), %xmm15
    movsd   %xmm15, 216(%rsp)    /* UstarL1 */
    movsd   %xmm14, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   %xmm15, 224(%rsp)    /* UstarL2 (uses vL)  -- wait formula: rho_s v_s N_s/D_s = UstarL0 * vL */
    movsd   %xmm14, %xmm15
    mulsd   %xmm3, %xmm15
    movsd   %xmm15, 232(%rsp)    /* UstarL3 */
    movsd   32(%rsp), %xmm15     /* EL */
    mulsd   168(%rsp), %xmm15    /* EL*NL */
    movsd   200(%rsp), %xmm14b
    .ifdef NEVER2
    .endif
    movsd   200(%rsp), %xmm14
    mulsd   160(%rsp), %xmm14    /* pstar*qstar */
    addsd   %xmm14, %xmm15
    movsd   %xmm4, %xmm14
    mulsd   %xmm1, %xmm14        /* pL*uL */
    subsd   %xmm14, %xmm15
    divsd   184(%rsp), %xmm15
    movsd   %xmm15, 240(%rsp)    /* UstarL4 */

    /* U*_R similarly */
    movsd   %xmm7, %xmm14
    mulsd   176(%rsp), %xmm14
    divsd   192(%rsp), %xmm14    /* rhoR*NR/DR */
    sub     $64, %rsp
    movsd   %xmm14, 0(%rsp)      /* UstarR0 */
    movsd   %xmm14, %xmm15
    mulsd   160+64(%rsp), %xmm15  /* qstar (offset adjust by 64) */
    movsd   %xmm15, 8(%rsp)       /* UstarR1 */
    movsd   %xmm14, %xmm15
    mulsd   %xmm9, %xmm15
    movsd   %xmm15, 16(%rsp)      /* UstarR2 */
    movsd   %xmm14, %xmm15
    mulsd   %xmm10, %xmm15
    movsd   %xmm15, 24(%rsp)      /* UstarR3 */
    movsd   40+64(%rsp), %xmm15   /* ER */
    mulsd   176+64(%rsp), %xmm15  /* ER*NR */
    movsd   200+64(%rsp), %xmm14
    mulsd   160+64(%rsp), %xmm14  /* pstar*qstar */
    addsd   %xmm14, %xmm15
    movsd   %xmm11, %xmm14
    mulsd   %xmm8, %xmm14          /* pR*uR */
    subsd   %xmm14, %xmm15
    divsd   192+64(%rsp), %xmm15
    movsd   %xmm15, 32(%rsp)       /* UstarR4 */

    /* Now compute UL (not star) and UR for use in the F^R formula if needed.
       UL = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL) */
    movsd   %xmm0, 40(%rsp)        /* reuse slot? we need more space; allocate fresh region */

    /* To keep things manageable, write out final decision logic now, reading
       from established offsets, with base pointer saved. Let's capture a
       stable base pointer for this "extended" frame. */
    mov     %rsp, %rbx             /* rbx = base of extended scratch (after extra 64 sub) */

    /* compute SL, SR, qstar from the earlier frame at rbx+64+16, +64+24, +64+160 */
    movsd   64+16(%rbx), %xmm0     /* SL */
    movsd   64+24(%rbx), %xmm1     /* SR */
    movsd   64+160(%rbx), %xmm2    /* qstar */

    xorpd   %xmm3, %xmm3
    comisd  %xmm3, %xmm0
    jb      .Lsl_neg

    /* SL >= 0: F^R = F_L  (non-hybrid-shock default; also hybrid S_L>0 case coincides) */
    movsd   64+48(%rbx), %xmm4
    movsd   %xmm4, 0(%r14)
    movsd   64+56(%rbx), %xmm4
    movsd   %xmm4, 8(%r14)
    movsd   64+64(%rbx), %xmm4
    movsd   %xmm4, 16(%r14)
    movsd   64+72(%rbx), %xmm4
    movsd   %xmm4, 24(%r14)
    movsd   64+80(%rbx), %xmm4
    movsd   %xmm4, 32(%r14)
    jmp     .Lriemann_store_done

.Lsl_neg:
    /* Determine hybrid+shock condition */
    mov     ARG_HYBRID(%rbp), %rax
    test    %rax, %rax
    jz      .Lnot_hybrid_branch

    /* check shock at A or B */
    mov     ARG_SHOCK(%rbp), %rdx
    mov     %r12, %rsi
    dec     %rsi
    inc     %rsi             /* A = f-1, index for shock array: shock[A+1] = shock[f] */
    movq    (%rdx,%r12,8), %rax     /* shock[(f-1)+1] = shock[f] -> A */
    mov     %rax, %rsi
    mov     (%rdx,%r12,8), %rax
    /* shock_B = shock[f+1] */
    lea     1(%r12), %rcx
    mov     (%rdx,%rcx,8), %rax
    or      %rsi, %rax
    test    %rax, %rax
    jz      .Lnot_hybrid_branch

    /* hybrid & shock: use HLL-type selection */
    comisd  %xmm3, %xmm1        /* SR vs 0 */
    jb      .Lhll_sr_neg
    /* SL<=0 (we're in SL<0 branch) and SR>=0: HLL average */
    /* compute (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) for each of 5 components */
    /* UL components stored at? We didn't save UL/UR plain states; compute now */
    /* UL = rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL  -- reload from original state via r9 pointer and EL from 64+32(rbx) */
    movsd   0(%r9), %xmm4        /* rhoL */
    movsd   ARG_SMALLD(%rbp), %xmm5
    maxsd   %xmm5, %xmm4
    movsd   8(%r9), %xmm5        /* uL */
    movsd   16(%r9), %xmm6       /* vL */
    movsd   24(%r9), %xmm7       /* wL */
    movsd   64+32(%rbx), %xmm8   /* EL */

    movsd   0(%r10), %xmm9       /* rhoR */
    movsd   ARG_SMALLD(%rbp), %xmm10
    maxsd   %xmm10, %xmm9
    movsd   8(%r10), %xmm10      /* uR */
    movsd   16(%r10), %xmm11     /* vR */
    movsd   24(%r10), %xmm12     /* wR */
    movsd   64+40(%rbx), %xmm13  /* ER */

    /* component 0: rho */
    movsd   %xmm9, %xmm14
    subsd   %xmm4, %xmm14       /* UR0-UL0 */
    mulsd   %xmm1, %xmm14
    mulsd   %xmm0, %xmm14       /* SR*SL*(UR0-UL0) */
    movsd   64+88(%rbx), %xmm15 /* FR0 */
    mulsd   %xmm1, %xmm15
    movsd   64+48(%rbx), %xmm2b2
    .ifdef NEVER3
    .endif
    movsd   64+48(%rbx), %xmm2
    mulsd   %xmm0, %xmm2
    subsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm1, %xmm15
    subsd   %xmm0, %xmm15
    divsd   %xmm15, %xmm14
    movsd   %xmm14, 0(%r14)

    /* component1: rho*u */
    movsd   %xmm9, %xmm14
    mulsd   %xmm10, %xmm14
    movsd   %xmm4, %xmm2
    mulsd   %xmm5, %xmm2
    subsd   %xmm2, %xmm14
    mulsd   %xmm1, %xmm14
    mulsd   %xmm0, %xmm14
    movsd   64+96(%rbx), %xmm15
    mulsd   %xmm1, %xmm15
    movsd   64+56(%rbx), %xmm2
    mulsd   %xmm0, %xmm2
    subsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm1, %xmm15
    subsd   %xmm0, %xmm15
    divsd   %xmm15, %xmm14
    movsd   %xmm14, 8(%r14)

    /* component2: rho*v */
    movsd   %xmm9, %xmm14
    mulsd   %xmm11, %xmm14
    movsd   %xmm4, %xmm2
    mulsd   %xmm6, %xmm2
    subsd   %xmm2, %xmm14
    mulsd   %xmm1, %xmm14
    mulsd   %xmm0, %xmm14
    movsd   64+104(%rbx), %xmm15
    mulsd   %xmm1, %xmm15
    movsd   64+64(%rbx), %xmm2
    mulsd   %xmm0, %xmm2
    subsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm1, %xmm15
    subsd   %xmm0, %xmm15
    divsd   %xmm15, %xmm14
    movsd   %xmm14, 16(%r14)

    /* component3: rho*w */
    movsd   %xmm9, %xmm14
    mulsd   %xmm12, %xmm14
    movsd   %xmm4, %xmm2
    mulsd   %xmm7, %xmm2
    subsd   %xmm2, %xmm14
    mulsd   %xmm1, %xmm14
    mulsd   %xmm0, %xmm14
    movsd   64+112(%rbx), %xmm15
    mulsd   %xmm1, %xmm15
    movsd   64+72(%rbx), %xmm2
    mulsd   %xmm0, %xmm2
    subsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm1, %xmm15
    subsd   %xmm0, %xmm15
    divsd   %xmm15, %xmm14
    movsd   %xmm14, 24(%r14)

    /* component4: E */
    movsd   %xmm13, %xmm14
    subsd   %xmm8, %xmm14
    mulsd   %xmm1, %xmm14
    mulsd   %xmm0, %xmm14
    movsd   64+120(%rbx), %xmm15
    mulsd   %xmm1, %xmm15
    movsd   64+80(%rbx), %xmm2
    mulsd   %xmm0, %xmm2
    subsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm1, %xmm15
    subsd   %xmm0, %xmm15
    divsd   %xmm15, %xmm14
    movsd   %xmm14, 32(%r14)

    jmp     .Lriemann_store_done

.Lhll_sr_neg:
    /* SR < 0: F^R = F_R */
    movsd   64+88(%rbx), %xmm4
    movsd   %xmm4, 0(%r14)
    movsd   64+96(%rbx), %xmm4
    movsd   %xmm4, 8(%r14)
    movsd   64+104(%rbx), %xmm4
    movsd   %xmm4, 16(%r14)
    movsd   64+112(%rbx), %xmm4
    movsd   %xmm4, 24(%r14)
    movsd   64+120(%rbx), %xmm4
    movsd   %xmm4, 32(%r14)
    jmp     .Lriemann_store_done

.Lnot_hybrid_branch:
    /* non-hybrid or no shock: SL<0 path, check qstar sign */
    xorpd   %xmm3, %xmm3
    comisd  %xmm3, %xmm2         /* qstar vs 0 */
    jb      .Lqstar_neg

    /* qstar >= 0: F = FL + SL*(UstarL - UL) */
    movsd   0(%rbx), %xmm4        /* UstarL0 */
    movsd   0(%r9), %xmm5
    movsd   ARG_SMALLD(%rbp), %xmm6
    maxsd   %xmm6, %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   64+48(%rbx), %xmm4
    movsd   %xmm4, 0(%r14)

    movsd   8(%rbx), %xmm4         /* UstarL1 */
    movsd   0(%r9), %xmm5
    movsd   ARG_SMALLD(%rbp), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   8(%r9), %xmm6
    mulsd   %xmm6, %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   64+56(%rbx), %xmm4
    movsd   %xmm4, 8(%r14)

    movsd   16(%rbx), %xmm4        /* UstarL2 */
    movsd   0(%r9), %xmm5
    movsd   ARG_SMALLD(%rbp), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   16(%r9), %xmm6
    mulsd   %xmm6, %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   64+64(%rbx), %xmm4
    movsd   %xmm4, 16(%r14)

    movsd   24(%rbx), %xmm4        /* UstarL3 */
    movsd   0(%r9), %xmm5
    movsd   ARG_SMALLD(%rbp), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   24(%r9), %xmm6
    mulsd   %xmm6, %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   64+72(%rbx), %xmm4
    movsd   %xmm4, 24(%r14)

    movsd   32(%rbx), %xmm4        /* UstarL4 */
    movsd   64+32(%rbx), %xmm5     /* EL */
    subsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   64+80(%rbx), %xmm4
    movsd   %xmm4, 32(%r14)
    jmp     .Lriemann_store_done

.Lqstar_neg:
    /* qstar<0: check SR */
    xorpd   %xmm3, %xmm3
    comisd  %xmm3, %xmm1
    jb      .Lsr_neg_default

    /* SR>=0: F = FR + SR*(UstarR - UR) */
    movsd   0(%rbx), %xmm4         /* UstarR0 */
    movsd   0(%r10), %xmm5
    movsd   ARG_SMALLD(%rbp), %xmm6
    maxsd   %xmm6, %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm1, %xmm4
    addsd   64+88(%rbx), %xmm4
    movsd   %xmm4, 0(%r14)

    movsd   8(%rbx), %xmm4
    movsd   0(%r10), %xmm5
    movsd   ARG_SMALLD(%rbp), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   8(%r10), %xmm6
    mulsd   %xmm6, %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm1, %xmm4
    addsd   64+96(%rbx), %xmm4
    movsd   %xmm4, 8(%r14)

    movsd   16(%rbx), %xmm4
    movsd   0(%r10), %xmm5
    movsd   ARG_SMALLD(%rbp), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   16(%r10), %xmm6
    mulsd   %xmm6, %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm1, %xmm4
    addsd   64+104(%rbx), %xmm4
    movsd   %xmm4, 16(%r14)

    movsd   24(%rbx), %xmm4
    movsd   0(%r10), %xmm5
    movsd   ARG_SMALLD(%rbp), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   24(%r10), %xmm6
    mulsd   %xmm6, %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm1, %xmm4
    addsd   64+112(%rbx), %xmm4
    movsd   %xmm4, 24(%r14)

    movsd   32(%rbx), %xmm4
    movsd   64+40(%rbx), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm1, %xmm4
    addsd   64+120(%rbx), %xmm4
    movsd   %xmm4, 32(%r14)
    jmp     .Lriemann_store_done

.Lsr_neg_default:
    /* otherwise F = FR */
    movsd   64+88(%rbx), %xmm4
    movsd   %xmm4, 0(%r14)
    movsd   64+96(%rbx), %xmm4
    movsd   %xmm4, 8(%r14)
    movsd   64+104(%rbx), %xmm4
    movsd   %xmm4, 16(%r14)
    movsd   64+112(%rbx), %xmm4
    movsd   %xmm4, 24(%r14)
    movsd   64+120(%rbx), %xmm4
    movsd   %xmm4, 32(%r14)

.Lriemann_store_done:
    add     $(16+16+32+64+64), %rsp   /* pop: 16(cL,cR)+16(SL,SR)+32(EL,ER,FL..)? recompute exactly */

.Lvisc_stage:
    /* Artificial viscosity using unreconstructed cells A and B */
    mov     ARG_CVISC(%rbp), %rax   /* NOTE: this is wrong type (double in xmm3 originally);
                                        reload properly below */
    movsd   ARG_CVISC(%rbp), %xmm0  /* cvisc */

    /* pointers to raw cell A and B in q[] */
    mov     %r12, %rax
    dec     %rax
    add     $4, %rax
    imul    $7, %rax, %rax
    mov     ARG_Q(%rbp), %rdx
    lea     (%rdx,%rax,8), %r8      /* cell A base */

    mov     %r12, %rax
    add     $4, %rax
    imul    $7, %rax, %rax
    lea     (%rdx,%rax,8), %r9b
    .ifdef NEVER4
    .endif
    lea     (%rdx,%rax,8), %r9      /* cell B base; reuse r9 (old VL ptr no longer needed) */

    movsd   0(%r8), %xmm1   /* rhoA */
    movsd   8(%r8), %xmm2   /* uA */
    movsd   16(%r8), %xmm3  /* vA */
    movsd   24(%r8), %xmm4  /* wA */
    movsd   48(%r8), %xmm5  /* epsA */

    movsd   0(%r9), %xmm6   /* rhoB */
    movsd   8(%r9), %xmm7   /* uB */
    movsd   16(%r9), %xmm8  /* vB */
    movsd   24(%r9), %xmm9  /* wB */
    movsd   48(%r9), %xmm10 /* epsB */

    /* nu = cvisc * max(uA-uB, 0) */
    movsd   %xmm2, %xmm11
    subsd   %xmm7, %xmm11
    xorpd   %xmm12, %xmm12
    maxsd   %xmm12, %xmm11
    mulsd   %xmm0, %xmm11    /* nu */

    /* EvA = 0.5*rhoA*(uA^2+vA^2+wA^2)+epsA */
    movsd   %xmm2, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   %xmm3, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm4, %xmm14
    mulsd   %xmm4, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm1, %xmm13
    mulsd   .Lhalf(%rip), %xmm13
    addsd   %xmm5, %xmm13     /* EvA */

    movsd   %xmm7, %xmm14
    mulsd   %xmm7, %xmm14
    movsd   %xmm8, %xmm15
    mulsd   %xmm8, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm9, %xmm15
    mulsd   %xmm9, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm6, %xmm14
    mulsd   .Lhalf(%rip), %xmm14
    addsd   %xmm10, %xmm14    /* EvB */

    /* WA = rhoA, rhoA*uA, rhoA*vA, rhoA*wA, EvA ; WB similarly */
    /* flux += nu*(WA - WB) */
    movsd   %xmm1, %xmm15
    subsd   %xmm6, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   0(%r14), %xmm15
    movsd   %xmm15, 0(%r14)

    movsd   %xmm1, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   %xmm6, %xmm12
    mulsd   %xmm7, %xmm12
    subsd   %xmm12, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   8(%r14), %xmm15
    movsd   %xmm15, 8(%r14)

    movsd   %xmm1, %xmm15
    mulsd   %xmm3, %xmm15
    movsd   %xmm6, %xmm12
    mulsd   %xmm8, %xmm12
    subsd   %xmm12, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   16(%r14), %xmm15
    movsd   %xmm15, 16(%r14)

    movsd   %xmm1, %xmm15
    mulsd   %xmm4, %xmm15
    movsd   %xmm6, %xmm12
    mulsd   %xmm9, %xmm12
    subsd   %xmm12, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   24(%r14), %xmm15
    movsd   %xmm15, 24(%r14)

    movsd   %xmm13, %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   32(%r14), %xmm15
    movsd   %xmm15, 32(%r14)

    inc     %r12
    jmp     .Lface_loop
.Lface_done:

    mov     %rbp, %rsp
    pop     %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
.Labsmask: .quad 0x7fffffffffffffff, 0x0000000000000000
    .align 8
.Leta:      .double 1e-99
.Lc085:     .double 0.85
.Lc075:     .double 0.75
.Linv010:   .double 10.0        /* multiply by this instead of dividing by 0.10 */
.Linv050:   .double 2.0
.Lone:      .double 1.0
.Lzero:     .double 0.0
.Lthird:    .double 0.333333333333333333
.Lm76:      .double -1.166666666666666667
.L116:      .double 1.833333333333333333
.Lm16:      .double -0.166666666666666667
.L56:       .double 0.833333333333333333
.L1312:     .double 1.083333333333333333
.Lquarter:  .double 0.25
.Lfour:     .double 4.0
.Lthree:    .double 3.0
.Leps36:    .double 1e-36
.Lgp1:      .double 0.1
.Lgp2:      .double 0.6
.Lgp3:      .double 0.3
.Lgm1:      .double 0.3
.Lgm2:      .double 0.6
.Lgm3:      .double 0.1
.Lhalf:     .double 0.5
