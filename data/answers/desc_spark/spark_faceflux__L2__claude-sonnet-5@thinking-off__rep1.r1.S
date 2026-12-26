/* spark_faceflux: x86-64 SysV AT&T assembly implementation
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 */
    .text
    .globl spark_faceflux
    .type spark_faceflux,@function

#define ARG_N      -8
#define ARG_Q      -16
#define ARG_SHOCK  -24
#define ARG_HYBRID -32
#define ARG_TINY   -40
#define ARG_SMALLD -48
#define ARG_SMALLP -56
#define ARG_CVISC  -64
#define ARG_FLUX   -72

#define LOC_FFLAT   -80
#define LOC_QP      -88
#define LOC_QM      -96
#define LOC_FTIL    -104

/* scratch area at rbp-256 downward (fixed size, 400 bytes) used inside
 * the per-face riemann solve. We reserve this permanently in the frame.
 */
#define SCR         -480   /* base of scratch block, 400 bytes used below */

/* offsets within scratch block (relative to SCR, all positive) */
#define S_RHOL   0
#define S_UL     8
#define S_VL     16
#define S_WL     24
#define S_PL     32
#define S_GL     40
#define S_EPSL   48
#define S_RHOR   56
#define S_UR     64
#define S_VR     72
#define S_WR     80
#define S_PR     88
#define S_GR     96
#define S_EPSR   104
#define S_CL     112
#define S_CR     120
#define S_SL     128
#define S_SR     136
#define S_EL     144
#define S_ER     152
#define S_FL0    160
#define S_FL1    168
#define S_FL2    176
#define S_FL3    184
#define S_FL4    192
#define S_FR0    200
#define S_FR1    208
#define S_FR2    216
#define S_FR3    224
#define S_FR4    232
#define S_QSTAR  240
#define S_NL     248
#define S_NR     256
#define S_DL     264
#define S_DR     272
#define S_PSTAR  280
#define S_USL0   288
#define S_USL1   296
#define S_USL2   304
#define S_USL3   312
#define S_USL4   320
#define S_USR0   328
#define S_USR1   336
#define S_USR2   344
#define S_USR3   352
#define S_USR4   360
#define S_UL0    368   /* UL plain state */
#define S_UL1    376
#define S_UL2    384
#define S_UL3    392
#define S_UL4    400
#define S_UR0    408
#define S_UR1    416
#define S_UR2    424
#define S_UR3    432
#define S_UR4    440

    .align 16
spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    sub     $512, %rsp

    mov     %rdi, ARG_N(%rbp)
    mov     %rsi, ARG_Q(%rbp)
    mov     %rdx, ARG_SHOCK(%rbp)
    mov     %rcx, ARG_HYBRID(%rbp)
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
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, LOC_FFLAT(%rbp)

    /* allocate Qplus, Qminus: size (n+2)*7 doubles each, for cells -1..n */
    lea     2(%r15), %rax
    imul    $7, %rax
    shl     $3, %rax
    add     $31, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, LOC_QP(%rbp)

    lea     2(%r15), %rax
    imul    $7, %rax
    shl     $3, %rax
    add     $31, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, LOC_QM(%rbp)

    /* allocate ftil array: j ranges -2..n+1, size n+4 doubles */
    lea     4(%r15), %rax
    shl     $3, %rax
    add     $31, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, LOC_FTIL(%rbp)

    mov     ARG_Q(%rbp), %r14      /* q base pointer, kept through flatten+recon passes */

    /* ===================== Flattening pass: compute ftil[j] for j=-2..n+1 */
    mov     $-2, %r12
.Lftil_loop:
    mov     %r15, %rax
    add     $1, %rax
    cmp     %rax, %r12
    jg      .Lftil_done

    mov     %r12, %rax
    add     $4, %rax
    imul    $7, %rax, %rax
    lea     (%r14,%rax,8), %rbx   /* pointer to cell j, var0 */

    movsd   32(%rbx), %xmm0        /* p_j */
    movsd   88(%rbx), %xmm1        /* p_{j+1} = 56+32 */
    movsd   -24(%rbx), %xmm2       /* p_{j-1} = -56+32 */
    movsd   144(%rbx), %xmm3       /* p_{j+2} = 112+32 */
    movsd   -80(%rbx), %xmm4       /* p_{j-2} = -112+32 */

    movsd   %xmm1, %xmm5
    subsd   %xmm2, %xmm5
    andpd   .Labsmask(%rip), %xmm5   /* Delta p_j in xmm5 */

    movsd   %xmm3, %xmm6
    subsd   %xmm4, %xmm6
    andpd   .Labsmask(%rip), %xmm6   /* |p2-p-2| */
    movsd   .Leta(%rip), %xmm7
    maxsd   %xmm7, %xmm6             /* denom b */

    movsd   %xmm5, %xmm8
    divsd   %xmm6, %xmm8             /* b_j */

    movsd   40(%rbx), %xmm9          /* gamma_j */
    mulsd   %xmm0, %xmm9             /* gamma_j*p_j */
    movsd   %xmm5, %xmm10
    divsd   %xmm9, %xmm10            /* Z_j */

    movsd   .Lc085(%rip), %xmm11
    subsd   %xmm8, %xmm11
    mulsd   .Linv010(%rip), %xmm11
    minsd   .Lone(%rip), %xmm11
    maxsd   .Lzero(%rip), %xmm11     /* a_j */

    movsd   .Lc075(%rip), %xmm12
    subsd   %xmm10, %xmm12
    mulsd   .Linv050(%rip), %xmm12
    minsd   .Lone(%rip), %xmm12
    maxsd   %xmm11, %xmm12           /* candidate f~ */

    movsd   64(%rbx), %xmm13         /* u_{j+1} = 56+8 */
    movsd   -48(%rbx), %xmm14        /* u_{j-1} = -56+8 */
    comisd  %xmm14, %xmm13
    jb      .Lftil_usecond
    movsd   .Lone(%rip), %xmm12
.Lftil_usecond:
    mov     LOC_FTIL(%rbp), %rax
    lea     2(%r12), %rcx
    lea     (%rax,%rcx,8), %rax
    movsd   %xmm12, (%rax)

    inc     %r12
    jmp     .Lftil_loop
.Lftil_done:

    /* f_C = min(ftil[C-1],ftil[C],ftil[C+1]) for C=-1..n, stored at LOC_FFLAT idx C+1 */
    mov     $-1, %r12
.Lfc_loop:
    cmp     %r15, %r12
    jg      .Lfc_done

    mov     LOC_FTIL(%rbp), %rax
    lea     1(%r12), %rcx          /* (C-1)+2 */
    movsd   (%rax,%rcx,8), %xmm0
    lea     2(%r12), %rcx          /* C+2 */
    movsd   (%rax,%rcx,8), %xmm1
    minsd   %xmm1, %xmm0
    lea     3(%r12), %rcx          /* (C+1)+2 */
    movsd   (%rax,%rcx,8), %xmm1
    minsd   %xmm1, %xmm0

    mov     LOC_FFLAT(%rbp), %rax
    lea     1(%r12), %rcx
    lea     (%rax,%rcx,8), %rdx
    movsd   %xmm0, (%rdx)

    inc     %r12
    jmp     .Lfc_loop
.Lfc_done:

    /* free ftil temp */
    lea     4(%r15), %rax
    shl     $3, %rax
    add     $31, %rax
    and     $-16, %rax
    add     %rax, %rsp

    /* ===================== Reconstruction pass ===================== */
    mov     $-1, %r12   /* C */
.Lrecon_loop:
    cmp     %r15, %r12
    jg      .Lrecon_done

    mov     LOC_FFLAT(%rbp), %rax
    lea     1(%r12), %rcx
    lea     (%rax,%rcx,8), %rax
    movsd   (%rax), %xmm15      /* f_C, preserved across var loop */

    xor     %r13, %r13
.Lrecon_var_loop:
    cmp     $7, %r13
    jge     .Lrecon_var_done

    mov     %r12, %rax
    add     $4, %rax
    imul    $7, %rax, %rax
    add     %r13, %rax
    lea     (%r14,%rax,8), %rbx

    movsd   -112(%rbx), %xmm0    /* q_{-2} */
    movsd   -56(%rbx), %xmm1     /* q_{-1} */
    movsd   (%rbx), %xmm2        /* q_0 */
    movsd   56(%rbx), %xmm3      /* q_1 */
    movsd   112(%rbx), %xmm4     /* q_2 */

    /* P1 */
    movsd   %xmm0, %xmm5
    mulsd   .Lthird(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .Lm76(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .L116(%rip), %xmm6
    addsd   %xmm6, %xmm5        /* P1 */

    /* P2 */
    movsd   %xmm1, %xmm6
    mulsd   .Lm16(%rip), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .L56(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lthird(%rip), %xmm7
    addsd   %xmm7, %xmm6         /* P2 */

    /* P3 */
    movsd   %xmm2, %xmm7
    mulsd   .Lthird(%rip), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   .L56(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm4, %xmm8
    mulsd   .Lm16(%rip), %xmm8
    addsd   %xmm8, %xmm7          /* P3 */

    /* M1 */
    movsd   %xmm0, %xmm8
    mulsd   .Lm16(%rip), %xmm8
    movsd   %xmm1, %xmm9
    mulsd   .L56(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   .Lthird(%rip), %xmm9
    addsd   %xmm9, %xmm8          /* M1 */

    /* M2 */
    movsd   %xmm1, %xmm9
    mulsd   .Lthird(%rip), %xmm9
    movsd   %xmm2, %xmm10
    mulsd   .L56(%rip), %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm3, %xmm10
    mulsd   .Lm16(%rip), %xmm10
    addsd   %xmm10, %xmm9          /* M2 */

    /* M3 */
    movsd   %xmm2, %xmm10
    mulsd   .L116(%rip), %xmm10
    movsd   %xmm3, %xmm11
    mulsd   .Lm76(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm4, %xmm11
    mulsd   .Lthird(%rip), %xmm11
    addsd   %xmm11, %xmm10          /* M3 */

    /* beta1 */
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
    addsd   %xmm12, %xmm11            /* beta1 */

    /* beta2 */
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
    addsd   %xmm13, %xmm12             /* beta2 */

    /* beta3 */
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
    addsd   %xmm14, %xmm13              /* beta3 */

    /* tau5 = |beta1-beta3| */
    movsd   %xmm11, %xmm0
    subsd   %xmm13, %xmm0
    andpd   .Labsmask(%rip), %xmm0      /* tau5 */

    /* alpha+ */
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
    movsd   %xmm0, %xmm14
    divsd   %xmm2, %xmm14
    addsd   .Lone(%rip), %xmm14
    mulsd   .Lgp3(%rip), %xmm14             /* alphaP3, stash in xmm14 then move to xmm2 */
    movsd   %xmm14, %xmm2

    movsd   %xmm3, %xmm14
    addsd   %xmm4, %xmm14
    addsd   %xmm2, %xmm14                   /* sumP */

    divsd   %xmm14, %xmm3
    divsd   %xmm14, %xmm4
    divsd   %xmm14, %xmm2

    mulsd   %xmm5, %xmm3
    mulsd   %xmm6, %xmm4
    mulsd   %xmm7, %xmm2
    addsd   %xmm4, %xmm3
    addsd   %xmm2, %xmm3                    /* Qplus combo sum in xmm3 */

    /* alpha- */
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

    /* reload fresh q0 */
    movsd   (%rbx), %xmm0

    /* Qp = f*combo + (1-f)*q0 */
    movsd   %xmm3, %xmm1
    mulsd   %xmm15, %xmm1
    movsd   .Lone(%rip), %xmm2
    subsd   %xmm15, %xmm2
    movsd   %xmm0, %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm1                      /* Qp */

    /* Qm = f*comboM + (1-f)*q0 */
    movsd   %xmm14, %xmm5
    mulsd   %xmm15, %xmm5
    movsd   %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5                      /* Qm */

    /* monotonicity */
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

    mov     LOC_QP(%rbp), %rax
    lea     1(%r12), %rcx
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

    /* ===================== Face flux pass ===================== */
    xor     %r12, %r12   /* f = 0..n */
.Lface_loop:
    cmp     %r15, %r12
    jg      .Lface_done

    lea     -1(%r12), %rax    /* A = f-1 */
    mov     %r12, %rcx         /* B = f */

    mov     LOC_QP(%rbp), %rdx
    lea     1(%rax), %r8
    imul    $7, %r8, %r8
    lea     (%rdx,%r8,8), %r9   /* VL pointer */

    mov     LOC_QM(%rbp), %rdx
    lea     1(%rcx), %r8
    imul    $7, %r8, %r8
    lea     (%rdx,%r8,8), %r10  /* VR pointer */

    /* load and clamp, store into scratch block at rbp+SCR */
    movsd   0(%r9), %xmm0
    movsd   ARG_SMALLD(%rbp), %xmm14
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, SCR+S_RHOL(%rbp)
    movsd   8(%r9), %xmm1
    movsd   %xmm1, SCR+S_UL(%rbp)
    movsd   16(%r9), %xmm2
    movsd   %xmm2, SCR+S_VL(%rbp)
    movsd   24(%r9), %xmm3
    movsd   %xmm3, SCR+S_WL(%rbp)
    movsd   32(%r9), %xmm4
    movsd   ARG_SMALLP(%rbp), %xmm14
    maxsd   %xmm14, %xmm4
    movsd   %xmm4, SCR+S_PL(%rbp)
    movsd   40(%r9), %xmm5
    movsd   %xmm5, SCR+S_GL(%rbp)
    movsd   48(%r9), %xmm6
    movsd   %xmm6, SCR+S_EPSL(%rbp)

    movsd   0(%r10), %xmm7
    movsd   ARG_SMALLD(%rbp), %xmm14
    maxsd   %xmm14, %xmm7
    movsd   %xmm7, SCR+S_RHOR(%rbp)
    movsd   8(%r10), %xmm8
    movsd   %xmm8, SCR+S_UR(%rbp)
    movsd   16(%r10), %xmm9
    movsd   %xmm9, SCR+S_VR(%rbp)
    movsd   24(%r10), %xmm10
    movsd   %xmm10, SCR+S_WR(%rbp)
    movsd   32(%r10), %xmm11
    movsd   ARG_SMALLP(%rbp), %xmm14
    maxsd   %xmm14, %xmm11
    movsd   %xmm11, SCR+S_PR(%rbp)
    movsd   40(%r10), %xmm12
    movsd   %xmm12, SCR+S_GR(%rbp)
    movsd   48(%r10), %xmm13
    movsd   %xmm13, SCR+S_EPSR(%rbp)

    /* flux output pointer */
    mov     ARG_FLUX(%rbp), %rdx
    lea     (%r12,%r12,4), %rax    /* 5*f */
    lea     (%rdx,%rax,8), %r14    /* flux ptr for this face */

    /* zero-flux check */
    movsd   ARG_TINY(%rbp), %xmm15
    xorpd   %xmm14, %xmm14
    xor     %r13, %r13

    movsd   SCR+S_RHOL(%rbp), %xmm0
    comisd  %xmm14, %xmm0
    jbe     .Lskip_rl
    comisd  %xmm15, %xmm0
    jae     .Lskip_rl
    mov     $1, %r13
.Lskip_rl:
    movsd   SCR+S_PL(%rbp), %xmm0
    comisd  %xmm14, %xmm0
    jbe     .Lskip_pl
    comisd  %xmm15, %xmm0
    jae     .Lskip_pl
    mov     $1, %r13
.Lskip_pl:
    movsd   SCR+S_RHOR(%rbp), %xmm0
    comisd  %xmm14, %xmm0
    jbe     .Lskip_rr
    comisd  %xmm15, %xmm0
    jae     .Lskip_rr
    mov     $1, %r13
.Lskip_rr:
    movsd   SCR+S_PR(%rbp), %xmm0
    comisd  %xmm14, %xmm0
    jbe     .Lskip_pr
    comisd  %xmm15, %xmm0
    jae     .Lskip_pr
    mov     $1, %r13
.Lskip_pr:

    test    %r13, %r13
    jnz     .Lzero_flux
    jmp     .Lriemann_core

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   %xmm0, 8(%r14)
    movsd   %xmm0, 16(%r14)
    movsd   %xmm0, 24(%r14)
    movsd   %xmm0, 32(%r14)
    jmp     .Lvisc_stage

.Lriemann_core:
    /* cL, cR */
    movsd   SCR+S_GL(%rbp), %xmm0
    mulsd   SCR+S_PL(%rbp), %xmm0
    divsd   SCR+S_RHOL(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, SCR+S_CL(%rbp)

    movsd   SCR+S_GR(%rbp), %xmm1
    mulsd   SCR+S_PR(%rbp), %xmm1
    divsd   SCR+S_RHOR(%rbp), %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   %xmm1, SCR+S_CR(%rbp)

    /* SL = min(uL-cL, uR-cR) */
    movsd   SCR+S_UL(%rbp), %xmm2
    subsd   %xmm0, %xmm2
    movsd   SCR+S_UR(%rbp), %xmm3
    subsd   %xmm1, %xmm3
    minsd   %xmm3, %xmm2
    movsd   %xmm2, SCR+S_SL(%rbp)

    /* SR = max(uL+cL, uR+cR) */
    movsd   SCR+S_UL(%rbp), %xmm4
    addsd   %xmm0, %xmm4
    movsd   SCR+S_UR(%rbp), %xmm5
    addsd   %xmm1, %xmm5
    maxsd   %xmm5, %xmm4
    movsd   %xmm4, SCR+S_SR(%rbp)

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2)+epsL */
    movsd   SCR+S_UL(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   SCR+S_VL(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   SCR+S_WL(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   SCR+S_RHOL(%rbp), %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    addsd   SCR+S_EPSL(%rbp), %xmm0
    movsd   %xmm0, SCR+S_EL(%rbp)

    movsd   SCR+S_UR(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   SCR+S_VR(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   SCR+S_WR(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   SCR+S_RHOR(%rbp), %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    addsd   SCR+S_EPSR(%rbp), %xmm0
    movsd   %xmm0, SCR+S_ER(%rbp)

    /* FL0 = rhoL*uL */
    movsd   SCR+S_RHOL(%rbp), %xmm0
    mulsd   SCR+S_UL(%rbp), %xmm0
    movsd   %xmm0, SCR+S_FL0(%rbp)
    /* FL1 = FL0*uL + pL */
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_UL(%rbp), %xmm1
    addsd   SCR+S_PL(%rbp), %xmm1
    movsd   %xmm1, SCR+S_FL1(%rbp)
    /* FL2 = FL0*vL */
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_VL(%rbp), %xmm1
    movsd   %xmm1, SCR+S_FL2(%rbp)
    /* FL3 = FL0*wL */
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_WL(%rbp), %xmm1
    movsd   %xmm1, SCR+S_FL3(%rbp)
    /* FL4 = (EL+pL)*uL */
    movsd   SCR+S_EL(%rbp), %xmm1
    addsd   SCR+S_PL(%rbp), %xmm1
    mulsd   SCR+S_UL(%rbp), %xmm1
    movsd   %xmm1, SCR+S_FL4(%rbp)

    movsd   SCR+S_RHOR(%rbp), %xmm0
    mulsd   SCR+S_UR(%rbp), %xmm0
    movsd   %xmm0, SCR+S_FR0(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_UR(%rbp), %xmm1
    addsd   SCR+S_PR(%rbp), %xmm1
    movsd   %xmm1, SCR+S_FR1(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_VR(%rbp), %xmm1
    movsd   %xmm1, SCR+S_FR2(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_WR(%rbp), %xmm1
    movsd   %xmm1, SCR+S_FR3(%rbp)
    movsd   SCR+S_ER(%rbp), %xmm1
    addsd   SCR+S_PR(%rbp), %xmm1
    mulsd   SCR+S_UR(%rbp), %xmm1
    movsd   %xmm1, SCR+S_FR4(%rbp)

    /* q* = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) /
            (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd   SCR+S_SR(%rbp), %xmm0
    subsd   SCR+S_UR(%rbp), %xmm0      /* SR-uR */
    movsd   SCR+S_RHOR(%rbp), %xmm1
    mulsd   %xmm0, %xmm1               /* denomR = rhoR*(SR-uR) */
    movsd   %xmm1, %xmm2
    mulsd   SCR+S_UR(%rbp), %xmm2       /* numR */

    movsd   SCR+S_SL(%rbp), %xmm3
    subsd   SCR+S_UL(%rbp), %xmm3      /* SL-uL */
    movsd   SCR+S_RHOL(%rbp), %xmm4
    mulsd   %xmm3, %xmm4               /* denomL = rhoL*(SL-uL) */
    movsd   %xmm4, %xmm5
    mulsd   SCR+S_UL(%rbp), %xmm5       /* numL */

    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   SCR+S_PL(%rbp), %xmm6
    subsd   SCR+S_PR(%rbp), %xmm6      /* numerator */

    movsd   %xmm1, %xmm7
    subsd   %xmm4, %xmm7               /* denominator */
    divsd   %xmm7, %xmm6                /* qstar */
    movsd   %xmm6, SCR+S_QSTAR(%rbp)

    /* NL, NR, DL, DR */
    movsd   SCR+S_SL(%rbp), %xmm0
    subsd   SCR+S_UL(%rbp), %xmm0
    movsd   %xmm0, SCR+S_NL(%rbp)
    movsd   SCR+S_SR(%rbp), %xmm1
    subsd   SCR+S_UR(%rbp), %xmm1
    movsd   %xmm1, SCR+S_NR(%rbp)
    movsd   SCR+S_SL(%rbp), %xmm2
    subsd   SCR+S_QSTAR(%rbp), %xmm2
    movsd   %xmm2, SCR+S_DL(%rbp)
    movsd   SCR+S_SR(%rbp), %xmm3
    subsd   SCR+S_QSTAR(%rbp), %xmm3
    movsd   %xmm3, SCR+S_DR(%rbp)

    /* p* = rhoL*NL*(qstar-uL)+pL */
    movsd   SCR+S_QSTAR(%rbp), %xmm0
    subsd   SCR+S_UL(%rbp), %xmm0
    mulsd   SCR+S_NL(%rbp), %xmm0
    mulsd   SCR+S_RHOL(%rbp), %xmm0
    addsd   SCR+S_PL(%rbp), %xmm0
    movsd   %xmm0, SCR+S_PSTAR(%rbp)

    /* U*_L */
    movsd   SCR+S_RHOL(%rbp), %xmm0
    mulsd   SCR+S_NL(%rbp), %xmm0
    divsd   SCR+S_DL(%rbp), %xmm0       /* rhoL*NL/DL */
    movsd   %xmm0, SCR+S_USL0(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_QSTAR(%rbp), %xmm1
    movsd   %xmm1, SCR+S_USL1(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_VL(%rbp), %xmm1
    movsd   %xmm1, SCR+S_USL2(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_WL(%rbp), %xmm1
    movsd   %xmm1, SCR+S_USL3(%rbp)

    movsd   SCR+S_EL(%rbp), %xmm1
    mulsd   SCR+S_NL(%rbp), %xmm1
    movsd   SCR+S_PSTAR(%rbp), %xmm2
    mulsd   SCR+S_QSTAR(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   SCR+S_PL(%rbp), %xmm2
    mulsd   SCR+S_UL(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   SCR+S_DL(%rbp), %xmm1
    movsd   %xmm1, SCR+S_USL4(%rbp)

    /* U*_R */
    movsd   SCR+S_RHOR(%rbp), %xmm0
    mulsd   SCR+S_NR(%rbp), %xmm0
    divsd   SCR+S_DR(%rbp), %xmm0
    movsd   %xmm0, SCR+S_USR0(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_QSTAR(%rbp), %xmm1
    movsd   %xmm1, SCR+S_USR1(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_VR(%rbp), %xmm1
    movsd   %xmm1, SCR+S_USR2(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_WR(%rbp), %xmm1
    movsd   %xmm1, SCR+S_USR3(%rbp)

    movsd   SCR+S_ER(%rbp), %xmm1
    mulsd   SCR+S_NR(%rbp), %xmm1
    movsd   SCR+S_PSTAR(%rbp), %xmm2
    mulsd   SCR+S_QSTAR(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   SCR+S_PR(%rbp), %xmm2
    mulsd   SCR+S_UR(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   SCR+S_DR(%rbp), %xmm1
    movsd   %xmm1, SCR+S_USR4(%rbp)

    /* UL plain, UR plain */
    movsd   SCR+S_RHOL(%rbp), %xmm0
    movsd   %xmm0, SCR+S_UL0(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_UL(%rbp), %xmm1
    movsd   %xmm1, SCR+S_UL1(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_VL(%rbp), %xmm1
    movsd   %xmm1, SCR+S_UL2(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_WL(%rbp), %xmm1
    movsd   %xmm1, SCR+S_UL3(%rbp)
    movsd   SCR+S_EL(%rbp), %xmm1
    movsd   %xmm1, SCR+S_UL4(%rbp)

    movsd   SCR+S_RHOR(%rbp), %xmm0
    movsd   %xmm0, SCR+S_UR0(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_UR(%rbp), %xmm1
    movsd   %xmm1, SCR+S_UR1(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_VR(%rbp), %xmm1
    movsd   %xmm1, SCR+S_UR2(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   SCR+S_WR(%rbp), %xmm1
    movsd   %xmm1, SCR+S_UR3(%rbp)
    movsd   SCR+S_ER(%rbp), %xmm1
    movsd   %xmm1, SCR+S_UR4(%rbp)

    movsd   SCR+S_SL(%rbp), %xmm0
    movsd   SCR+S_SR(%rbp), %xmm1
    movsd   SCR+S_QSTAR(%rbp), %xmm2
    xorpd   %xmm3, %xmm3

    comisd  %xmm3, %xmm0
    jb      .Lsl_neg

    /* SL>=0: F = FL */
    movsd   SCR+S_FL0(%rbp), %xmm4
    movsd   %xmm4, 0(%r14)
    movsd   SCR+S_FL1(%rbp), %xmm4
    movsd   %xmm4, 8(%r14)
    movsd   SCR+S_FL2(%rbp), %xmm4
    movsd   %xmm4, 16(%r14)
    movsd   SCR+S_FL3(%rbp), %xmm4
    movsd   %xmm4, 24(%r14)
    movsd   SCR+S_FL4(%rbp), %xmm4
    movsd   %xmm4, 32(%r14)
    jmp     .Lriemann_store_done

.Lsl_neg:
    mov     ARG_HYBRID(%rbp), %rax
    test    %rax, %rax
    jz      .Lnot_hybrid_branch

    mov     ARG_SHOCK(%rbp), %rdx
    mov     (%rdx,%r12,8), %rax        /* shock[f] = shock_A (A+1 = f) */
    lea     1(%r12), %rcx
    mov     (%rdx,%rcx,8), %rsi        /* shock[f+1] = shock_B */
    or      %rsi, %rax
    test    %rax, %rax
    jz      .Lnot_hybrid_branch

    /* hybrid & shock path: SL<0 here (we branched on SL<0 already is false..
       actually we are in sl_neg meaning SL<0). Hybrid rule:
       F=FL if SL>0 (not possible here); F=FR if SL<=0 and SR<0; else HLL. */
    comisd  %xmm3, %xmm1     /* SR vs 0 */
    jb      .Lhll_sr_neg

    /* HLL average */
    movsd   %xmm1, %xmm4          /* SR */
    subsd   %xmm0, %xmm4          /* SR-SL */
    movsd   %xmm4, SCR+S_PSTAR(%rbp)   /* reuse PSTAR slot for (SR-SL) now safe */

    /* component 0 */
    movsd   SCR+S_UR0(%rbp), %xmm4
    subsd   SCR+S_UL0(%rbp), %xmm4
    mulsd   %xmm1, %xmm4
    mulsd   %xmm0, %xmm4
    movsd   SCR+S_FR0(%rbp), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   SCR+S_FL0(%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    divsd   SCR+S_PSTAR(%rbp), %xmm4
    movsd   %xmm4, 0(%r14)

    /* component 1 */
    movsd   SCR+S_UR1(%rbp), %xmm4
    subsd   SCR+S_UL1(%rbp), %xmm4
    mulsd   %xmm1, %xmm4
    mulsd   %xmm0, %xmm4
    movsd   SCR+S_FR1(%rbp), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   SCR+S_FL1(%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    divsd   SCR+S_PSTAR(%rbp), %xmm4
    movsd   %xmm4, 8(%r14)

    /* component 2 */
    movsd   SCR+S_UR2(%rbp), %xmm4
    subsd   SCR+S_UL2(%rbp), %xmm4
    mulsd   %xmm1, %xmm4
    mulsd   %xmm0, %xmm4
    movsd   SCR+S_FR2(%rbp), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   SCR+S_FL2(%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    divsd   SCR+S_PSTAR(%rbp), %xmm4
    movsd   %xmm4, 16(%r14)

    /* component 3 */
    movsd   SCR+S_UR3(%rbp), %xmm4
    subsd   SCR+S_UL3(%rbp), %xmm4
    mulsd   %xmm1, %xmm4
    mulsd   %xmm0, %xmm4
    movsd   SCR+S_FR3(%rbp), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   SCR+S_FL3(%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    divsd   SCR+S_PSTAR(%rbp), %xmm4
    movsd   %xmm4, 24(%r14)

    /* component 4 */
    movsd   SCR+S_UR4(%rbp), %xmm4
    subsd   SCR+S_UL4(%rbp), %xmm4
    mulsd   %xmm1, %xmm4
    mulsd   %xmm0, %xmm4
    movsd   SCR+S_FR4(%rbp), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   SCR+S_FL4(%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    divsd   SCR+S_PSTAR(%rbp), %xmm4
    movsd   %xmm4, 32(%r14)

    jmp     .Lriemann_store_done

.Lhll_sr_neg:
    /* SR<0: F = FR */
    movsd   SCR+S_FR0(%rbp), %xmm4
    movsd   %xmm4, 0(%r14)
    movsd   SCR+S_FR1(%rbp), %xmm4
    movsd   %xmm4, 8(%r14)
    movsd   SCR+S_FR2(%rbp), %xmm4
    movsd   %xmm4, 16(%r14)
    movsd   SCR+S_FR3(%rbp), %xmm4
    movsd   %xmm4, 24(%r14)
    movsd   SCR+S_FR4(%rbp), %xmm4
    movsd   %xmm4, 32(%r14)
    jmp     .Lriemann_store_done

.Lnot_hybrid_branch:
    /* SL<0 path: check qstar */
    comisd  %xmm3, %xmm2
    jb      .Lqstar_neg

    /* qstar>=0: F = FL + SL*(UstarL - UL) */
    movsd   SCR+S_USL0(%rbp), %xmm4
    subsd   SCR+S_UL0(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    addsd   SCR+S_FL0(%rbp), %xmm4
    movsd   %xmm4, 0(%r14)

    movsd   SCR+S_USL1(%rbp), %xmm4
    subsd   SCR+S_UL1(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    addsd   SCR+S_FL1(%rbp), %xmm4
    movsd   %xmm4, 8(%r14)

    movsd   SCR+S_USL2(%rbp), %xmm4
    subsd   SCR+S_UL2(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    addsd   SCR+S_FL2(%rbp), %xmm4
    movsd   %xmm4, 16(%r14)

    movsd   SCR+S_USL3(%rbp), %xmm4
    subsd   SCR+S_UL3(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    addsd   SCR+S_FL3(%rbp), %xmm4
    movsd   %xmm4, 24(%r14)

    movsd   SCR+S_USL4(%rbp), %xmm4
    subsd   SCR+S_UL4(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    addsd   SCR+S_FL4(%rbp), %xmm4
    movsd   %xmm4, 32(%r14)

    jmp     .Lriemann_store_done

.Lqstar_neg:
    comisd  %xmm3, %xmm1
    jb      .Lsr_neg_default

    /* SR>=0: F = FR + SR*(UstarR - UR) */
    movsd   SCR+S_USR0(%rbp), %xmm4
    subsd   SCR+S_UR0(%rbp), %xmm4
    mulsd   %xmm1, %xmm4
    addsd   SCR+S_FR0(%rbp), %xmm4
    movsd   %xmm4, 0(%r14)

    movsd   SCR+S_USR1(%rbp), %xmm4
    subsd   SCR+S_UR1(%rbp), %xmm4
    mulsd   %xmm1, %xmm4
    addsd   SCR+S_FR1(%rbp), %xmm4
    movsd   %xmm4, 8(%r14)

    movsd   SCR+S_USR2(%rbp), %xmm4
    subsd   SCR+S_UR2(%rbp), %xmm4
    mulsd   %xmm1, %xmm4
    addsd   SCR+S_FR2(%rbp), %xmm4
    movsd   %xmm4, 16(%r14)

    movsd   SCR+S_USR3(%rbp), %xmm4
    subsd   SCR+S_UR3(%rbp), %xmm4
    mulsd   %xmm1, %xmm4
    addsd   SCR+S_FR3(%rbp), %xmm4
    movsd   %xmm4, 24(%r14)

    movsd   SCR+S_USR4(%rbp), %xmm4
    subsd   SCR+S_UR4(%rbp), %xmm4
    mulsd   %xmm1, %xmm4
    addsd   SCR+S_FR4(%rbp), %xmm4
    movsd   %xmm4, 32(%r14)

    jmp     .Lriemann_store_done

.Lsr_neg_default:
    movsd   SCR+S_FR0(%rbp), %xmm4
    movsd   %xmm4, 0(%r14)
    movsd   SCR+S_FR1(%rbp), %xmm4
    movsd   %xmm4, 8(%r14)
    movsd   SCR+S_FR2(%rbp), %xmm4
    movsd   %xmm4, 16(%r14)
    movsd   SCR+S_FR3(%rbp), %xmm4
    movsd   %xmm4, 24(%r14)
    movsd   SCR+S_FR4(%rbp), %xmm4
    movsd   %xmm4, 32(%r14)

.Lriemann_store_done:

.Lvisc_stage:
    /* Artificial viscosity using unreconstructed cells A and B */
    movsd   ARG_CVISC(%rbp), %xmm0  /* cvisc */

    lea     -1(%r12), %rax
    add     $4, %rax
    imul    $7, %rax, %rax
    mov     ARG_Q(%rbp), %rdx
    lea     (%rdx,%rax,8), %r8      /* cell A base */

    mov     %r12, %rax
    add     $4, %rax
    imul    $7, %rax, %rax
    lea     (%rdx,%rax,8), %r9      /* cell B base */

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

    /* nu = cvisc*max(uA-uB,0) */
    movsd   %xmm2, %xmm11
    subsd   %xmm7, %xmm11
    xorpd   %xmm12, %xmm12
    maxsd   %xmm12, %xmm11
    mulsd   %xmm0, %xmm11    /* nu */

    /* EvA */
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

    /* EvB */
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

    /* component 0: rhoA - rhoB */
    movsd   %xmm1, %xmm15
    subsd   %xmm6, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   0(%r14), %xmm15
    movsd   %xmm15, 0(%r14)

    /* component 1: rhoA*uA - rhoB*uB */
    movsd   %xmm1, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   %xmm6, %xmm12
    mulsd   %xmm7, %xmm12
    subsd   %xmm12, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   8(%r14), %xmm15
    movsd   %xmm15, 8(%r14)

    /* component 2: rhoA*vA - rhoB*vB */
    movsd   %xmm1, %xmm15
    mulsd   %xmm3, %xmm15
    movsd   %xmm6, %xmm12
    mulsd   %xmm8, %xmm12
    subsd   %xmm12, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   16(%r14), %xmm15
    movsd   %xmm15, 16(%r14)

    /* component 3: rhoA*wA - rhoB*wB */
    movsd   %xmm1, %xmm15
    mulsd   %xmm4, %xmm15
    movsd   %xmm6, %xmm12
    mulsd   %xmm9, %xmm12
    subsd   %xmm12, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   24(%r14), %xmm15
    movsd   %xmm15, 24(%r14)

    /* component 4: EvA - EvB */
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
.Linv010:   .double 10.0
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
