/* ni_faceflux - x86-64 System V, AT&T syntax, SSE2 scalar
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *
 * Fixed-size stack frame only (no VLAs): for every face the two needed
 * reconstructed states are recomputed on the fly.
 */

    .text
    .globl ni_faceflux
    .type  ni_faceflux, @function

/* ---- fixed frame layout relative to %rbp ----
   -8..-40 : saved rbx, r12, r13, r14, r15
   scratch from -64 down, all inside the fixed frame of S_FRAME bytes   */
#define S_N        -64
#define S_Q        -72
#define S_SHOCK    -80
#define S_HYBRID   -88
#define S_FLUX     -96
#define S_TINY    -104
#define S_SMALLD  -112
#define S_SMALLP  -120
#define S_CVISC   -128
#define S_F       -136
#define S_TMP     -144
#define S_TMP2    -152
#define S_COEF    -160
#define S_VR      -168
#define S_VL      -176
#define S_CELL    -184
#define S_SIDE    -192
#define S_DST     -200
#define S_RET     -208

#define S_LS      -288          /* 7 doubles: -288 .. -240 */
#define S_RS      -384          /* 7 doubles: -384 .. -336 */

#define S_SL      -392
#define S_SR      -400
#define S_QS      -408
#define S_PS      -416

#define S_UL      -480          /* 5 doubles: -480 .. -448 */
#define S_UR      -520          /* 5 doubles: -520 .. -488 */
#define S_FL      -560          /* 5 doubles: -560 .. -528 */
#define S_FR      -600          /* 5 doubles: -600 .. -568 */

#define S_FRAME   1024

ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx                    /* rbp-8  */
    pushq   %r12                    /* rbp-16 */
    pushq   %r13                    /* rbp-24 */
    pushq   %r14                    /* rbp-32 */
    pushq   %r15                    /* rbp-40 */
    subq    $S_FRAME, %rsp

    movq    %rdi, S_N(%rbp)
    movq    %rsi, S_Q(%rbp)
    movq    %rdx, S_SHOCK(%rbp)
    movq    %rcx, S_HYBRID(%rbp)
    movsd   %xmm0, S_TINY(%rbp)
    movsd   %xmm1, S_SMALLD(%rbp)
    movsd   %xmm2, S_SMALLP(%rbp)
    movsd   %xmm3, S_CVISC(%rbp)
    movq    16(%rbp), %rax          /* 9th argument: flux */
    movq    %rax, S_FLUX(%rbp)

/* ========================= faces 0 .. n ========================= */
    movq    $0, S_F(%rbp)
.Lface_loop:
    movq    S_F(%rbp), %rax
    cmpq    S_N(%rbp), %rax
    jg      .Lface_done

    /* left state = right-face value of cell f-1 */
    movq    S_F(%rbp), %rax
    decq    %rax
    movq    %rax, S_CELL(%rbp)
    movq    $0, S_SIDE(%rbp)
    leaq    S_LS(%rbp), %rax
    movq    %rax, S_DST(%rbp)
    leaq    .Lret_a(%rip), %rax
    movq    %rax, S_RET(%rbp)
    jmp     .Lrecon
.Lret_a:

    /* right state = left-face value of cell f */
    movq    S_F(%rbp), %rax
    movq    %rax, S_CELL(%rbp)
    movq    $1, S_SIDE(%rbp)
    leaq    S_RS(%rbp), %rax
    movq    %rax, S_DST(%rbp)
    leaq    .Lret_b(%rip), %rax
    movq    %rax, S_RET(%rbp)
    jmp     .Lrecon
.Lret_b:

    /* flux pointer for this face */
    movq    S_F(%rbp), %rax
    imulq   $40, %rax, %rax
    addq    S_FLUX(%rbp), %rax
    movq    %rax, %r15

    /* ---- vacuum test ---- */
    movsd   S_LS+0(%rbp), %xmm0
    minsd   S_RS+0(%rbp), %xmm0
    minsd   S_LS+32(%rbp), %xmm0
    minsd   S_RS+32(%rbp), %xmm0
    comisd  S_TINY(%rbp), %xmm0
    jb      .Lzero_flux

    /* ---- sound speeds and Davis wave speeds ---- */
    movsd   S_LS+40(%rbp), %xmm0
    mulsd   S_LS+32(%rbp), %xmm0
    divsd   S_LS+0(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0            /* aL */
    movsd   S_RS+40(%rbp), %xmm1
    mulsd   S_RS+32(%rbp), %xmm1
    divsd   S_RS+0(%rbp), %xmm1
    sqrtsd  %xmm1, %xmm1            /* aR */

    movsd   S_LS+8(%rbp), %xmm2
    subsd   %xmm0, %xmm2
    movsd   S_RS+8(%rbp), %xmm3
    subsd   %xmm1, %xmm3
    minsd   %xmm3, %xmm2
    movsd   %xmm2, S_SL(%rbp)

    movsd   S_LS+8(%rbp), %xmm2
    addsd   %xmm0, %xmm2
    movsd   S_RS+8(%rbp), %xmm3
    addsd   %xmm1, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   %xmm2, S_SR(%rbp)

    /* ---- conserved UL ---- */
    movsd   S_LS+0(%rbp), %xmm0
    movsd   %xmm0, S_UL+0(%rbp)
    movsd   S_LS+8(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UL+8(%rbp)
    movsd   S_LS+16(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UL+16(%rbp)
    movsd   S_LS+24(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UL+24(%rbp)
    movsd   S_LS+8(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   S_LS+16(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   S_LS+24(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   .Lchalf(%rip), %xmm2
    addsd   S_LS+48(%rbp), %xmm2
    movsd   %xmm2, S_UL+32(%rbp)

    /* ---- conserved UR ---- */
    movsd   S_RS+0(%rbp), %xmm0
    movsd   %xmm0, S_UR+0(%rbp)
    movsd   S_RS+8(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UR+8(%rbp)
    movsd   S_RS+16(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UR+16(%rbp)
    movsd   S_RS+24(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_UR+24(%rbp)
    movsd   S_RS+8(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   S_RS+16(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   S_RS+24(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   .Lchalf(%rip), %xmm2
    addsd   S_RS+48(%rbp), %xmm2
    movsd   %xmm2, S_UR+32(%rbp)

    /* ---- physical flux FL ---- */
    movsd   S_LS+8(%rbp), %xmm7     /* uL */
    movsd   S_UL+0(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, S_FL+0(%rbp)
    movsd   S_UL+8(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   S_LS+32(%rbp), %xmm0
    movsd   %xmm0, S_FL+8(%rbp)
    movsd   S_UL+16(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, S_FL+16(%rbp)
    movsd   S_UL+24(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, S_FL+24(%rbp)
    movsd   S_UL+32(%rbp), %xmm0
    addsd   S_LS+32(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, S_FL+32(%rbp)

    /* ---- physical flux FR ---- */
    movsd   S_RS+8(%rbp), %xmm7     /* uR */
    movsd   S_UR+0(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, S_FR+0(%rbp)
    movsd   S_UR+8(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   S_RS+32(%rbp), %xmm0
    movsd   %xmm0, S_FR+8(%rbp)
    movsd   S_UR+16(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, S_FR+16(%rbp)
    movsd   S_UR+24(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, S_FR+24(%rbp)
    movsd   S_UR+32(%rbp), %xmm0
    addsd   S_RS+32(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, S_FR+32(%rbp)

    /* ---- HLL (hybrid and a shock flag) or HLLC ---- */
    cmpq    $0, S_HYBRID(%rbp)
    je      .Lhllc
    movq    S_SHOCK(%rbp), %rax
    movq    S_F(%rbp), %rcx
    movq    (%rax,%rcx,8), %rbx     /* shock[f]   = cell f-1 */
    orq     8(%rax,%rcx,8), %rbx    /* shock[f+1] = cell f   */
    testq   %rbx, %rbx
    jz      .Lhllc

/* ---------------------------- HLL ---------------------------- */
    xorpd   %xmm7, %xmm7
    movsd   S_SL(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    ja      .Lcopy_FL
    movsd   S_SR(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    jb      .Lcopy_FR
    movsd   S_SR(%rbp), %xmm5
    movsd   S_SL(%rbp), %xmm6
    movapd  %xmm5, %xmm4
    subsd   %xmm6, %xmm4            /* SR - SL */
    movapd  %xmm5, %xmm3
    mulsd   %xmm6, %xmm3            /* SR * SL */
    xorq    %rbx, %rbx
.Lhll_k:
    movsd   S_FL(%rbp,%rbx,8), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   S_FR(%rbp,%rbx,8), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   S_UR(%rbp,%rbx,8), %xmm2
    subsd   S_UL(%rbp,%rbx,8), %xmm2
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, (%r15,%rbx,8)
    incq    %rbx
    cmpq    $5, %rbx
    jl      .Lhll_k
    jmp     .Lvisc

/* ---------------------------- HLLC --------------------------- */
.Lhllc:
    xorpd   %xmm7, %xmm7
    movsd   S_SL(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    jae     .Lcopy_FL
    movsd   S_SR(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    jb      .Lcopy_FR

    movsd   S_SL(%rbp), %xmm0
    subsd   S_LS+8(%rbp), %xmm0
    mulsd   S_LS+0(%rbp), %xmm0     /* mL */
    movsd   S_SR(%rbp), %xmm1
    subsd   S_RS+8(%rbp), %xmm1
    mulsd   S_RS+0(%rbp), %xmm1     /* mR */

    movapd  %xmm1, %xmm2
    mulsd   S_RS+8(%rbp), %xmm2     /* mR uR */
    movapd  %xmm0, %xmm3
    mulsd   S_LS+8(%rbp), %xmm3     /* mL uL */
    subsd   %xmm3, %xmm2
    addsd   S_LS+32(%rbp), %xmm2
    subsd   S_RS+32(%rbp), %xmm2
    movapd  %xmm1, %xmm4
    subsd   %xmm0, %xmm4            /* mR - mL */
    divsd   %xmm4, %xmm2            /* qs */
    movsd   %xmm2, S_QS(%rbp)

    movapd  %xmm2, %xmm5
    subsd   S_LS+8(%rbp), %xmm5
    mulsd   %xmm0, %xmm5
    addsd   S_LS+32(%rbp), %xmm5    /* ps */
    movsd   %xmm5, S_PS(%rbp)

    xorpd   %xmm7, %xmm7
    movsd   S_QS(%rbp), %xmm0
    comisd  %xmm7, %xmm0
    jb      .Lstar_right

    movsd   S_SL(%rbp), %xmm15      /* S   */
    movsd   S_LS+0(%rbp), %xmm8     /* rho */
    movsd   S_LS+8(%rbp), %xmm9     /* u   */
    movsd   S_LS+16(%rbp), %xmm10   /* v   */
    movsd   S_LS+24(%rbp), %xmm11   /* w   */
    movsd   S_LS+32(%rbp), %xmm12   /* p   */
    movsd   S_UL+32(%rbp), %xmm13   /* E   */
    leaq    S_UL(%rbp), %r12
    leaq    S_FL(%rbp), %rbx
    jmp     .Lstar_common
.Lstar_right:
    movsd   S_SR(%rbp), %xmm15
    movsd   S_RS+0(%rbp), %xmm8
    movsd   S_RS+8(%rbp), %xmm9
    movsd   S_RS+16(%rbp), %xmm10
    movsd   S_RS+24(%rbp), %xmm11
    movsd   S_RS+32(%rbp), %xmm12
    movsd   S_UR+32(%rbp), %xmm13
    leaq    S_UR(%rbp), %r12
    leaq    S_FR(%rbp), %rbx
.Lstar_common:
    movapd  %xmm15, %xmm0
    subsd   %xmm9, %xmm0            /* k = S - u  */
    movapd  %xmm15, %xmm1
    subsd   S_QS(%rbp), %xmm1       /* d = S - qs */
    movapd  %xmm8, %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2            /* rho* */

    movapd  %xmm2, %xmm3
    subsd   0(%r12), %xmm3
    mulsd   %xmm15, %xmm3
    addsd   0(%rbx), %xmm3
    movsd   %xmm3, 0(%r15)

    movapd  %xmm2, %xmm3
    mulsd   S_QS(%rbp), %xmm3
    subsd   8(%r12), %xmm3
    mulsd   %xmm15, %xmm3
    addsd   8(%rbx), %xmm3
    movsd   %xmm3, 8(%r15)

    movapd  %xmm2, %xmm3
    mulsd   %xmm10, %xmm3
    subsd   16(%r12), %xmm3
    mulsd   %xmm15, %xmm3
    addsd   16(%rbx), %xmm3
    movsd   %xmm3, 16(%r15)

    movapd  %xmm2, %xmm3
    mulsd   %xmm11, %xmm3
    subsd   24(%r12), %xmm3
    mulsd   %xmm15, %xmm3
    addsd   24(%rbx), %xmm3
    movsd   %xmm3, 24(%r15)

    movapd  %xmm13, %xmm3
    mulsd   %xmm0, %xmm3            /* E k */
    movsd   S_PS(%rbp), %xmm4
    mulsd   S_QS(%rbp), %xmm4
    addsd   %xmm4, %xmm3            /* + ps qs */
    movapd  %xmm12, %xmm4
    mulsd   %xmm9, %xmm4
    subsd   %xmm4, %xmm3            /* - p u */
    divsd   %xmm1, %xmm3
    subsd   32(%r12), %xmm3
    mulsd   %xmm15, %xmm3
    addsd   32(%rbx), %xmm3
    movsd   %xmm3, 32(%r15)
    jmp     .Lvisc

.Lcopy_FL:
    movsd   S_FL+0(%rbp), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   S_FL+8(%rbp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   S_FL+16(%rbp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   S_FL+24(%rbp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   S_FL+32(%rbp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .Lvisc

.Lcopy_FR:
    movsd   S_FR+0(%rbp), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   S_FR+8(%rbp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   S_FR+16(%rbp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   S_FR+24(%rbp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   S_FR+32(%rbp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .Lvisc

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)

/* ----------------- step 4: artificial viscosity ----------------- */
.Lvisc:
    movsd   S_CVISC(%rbp), %xmm15
    xorpd   %xmm7, %xmm7
    ucomisd %xmm7, %xmm15
    jp      .Lvisc_do
    je      .Lface_next
.Lvisc_do:
    /* A = cell f-1 -> q + 56*(f+2) ;  B = cell f -> A + 56 */
    movq    S_F(%rbp), %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax
    addq    S_Q(%rbp), %rax
    movq    %rax, %r12
    leaq    56(%rax), %r13

    movsd   8(%r12), %xmm0
    subsd   8(%r13), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movapd  %xmm0, %xmm14           /* nu */

    movsd   0(%r12), %xmm8          /* rhoA */
    movsd   8(%r12), %xmm1          /* uA   */
    movsd   16(%r12), %xmm2         /* vA   */
    movsd   24(%r12), %xmm3         /* wA   */

    /* mass */
    movapd  %xmm8, %xmm4
    subsd   0(%r13), %xmm4
    mulsd   %xmm14, %xmm4
    addsd   0(%r15), %xmm4
    movsd   %xmm4, 0(%r15)
    /* x-momentum */
    movapd  %xmm8, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   0(%r13), %xmm5
    mulsd   8(%r13), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm14, %xmm4
    addsd   8(%r15), %xmm4
    movsd   %xmm4, 8(%r15)
    /* y-momentum */
    movapd  %xmm8, %xmm4
    mulsd   %xmm2, %xmm4
    movsd   0(%r13), %xmm5
    mulsd   16(%r13), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm14, %xmm4
    addsd   16(%r15), %xmm4
    movsd   %xmm4, 16(%r15)
    /* z-momentum */
    movapd  %xmm8, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   0(%r13), %xmm5
    mulsd   24(%r13), %xmm5
    subsd   %xmm5, %xmm4
    mulsd   %xmm14, %xmm4
    addsd   24(%r15), %xmm4
    movsd   %xmm4, 24(%r15)
    /* energy */
    movapd  %xmm1, %xmm4
    mulsd   %xmm4, %xmm4
    movapd  %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    movapd  %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm8, %xmm4
    mulsd   .Lchalf(%rip), %xmm4
    addsd   48(%r12), %xmm4         /* EA */

    movsd   8(%r13), %xmm6
    mulsd   %xmm6, %xmm6
    movsd   16(%r13), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm6
    movsd   24(%r13), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm6
    mulsd   0(%r13), %xmm6
    mulsd   .Lchalf(%rip), %xmm6
    addsd   48(%r13), %xmm6         /* EB */

    subsd   %xmm6, %xmm4
    mulsd   %xmm14, %xmm4
    addsd   32(%r15), %xmm4
    movsd   %xmm4, 32(%r15)

.Lface_next:
    incq    S_F(%rbp)
    jmp     .Lface_loop
.Lface_done:

    addq    $S_FRAME, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ================================================================
   Internal routine, entered by jmp, returns with jmp *S_RET(%rbp).
   In : S_CELL = cell index c, S_SIDE (0 = right face, 1 = left face),
        S_DST  = address of 7 doubles to fill.
   Clobbers rax, rbx, r12, r13, r14 and all xmm registers.
   ================================================================ */
.Lrecon:
    /* r12 = base of cell c = q + 56*(c+3) */
    movq    S_CELL(%rbp), %rax
    addq    $3, %rax
    imulq   $56, %rax, %rax
    addq    S_Q(%rbp), %rax
    movq    %rax, %r12

    /* ---------------- step 1: flattening coefficient ---------------- */
    movsd   88(%r12), %xmm7         /* p(c+1) */
    subsd   -24(%r12), %xmm7        /* p(c-1) */
    andpd   .Labsmask(%rip), %xmm7  /* d */

    movsd   144(%r12), %xmm1        /* p(c+2) */
    subsd   -80(%r12), %xmm1        /* p(c-2) */
    andpd   .Labsmask(%rip), %xmm1
    maxsd   .Lc1em99(%rip), %xmm1
    movapd  %xmm7, %xmm3
    divsd   %xmm1, %xmm3            /* b */

    movsd   40(%r12), %xmm4         /* gamma(c) */
    mulsd   32(%r12), %xmm4         /* gamma*p(c) */
    movapd  %xmm7, %xmm5
    divsd   %xmm4, %xmm5            /* z */

    movsd   64(%r12), %xmm0         /* u(c+1) */
    comisd  8(%r12), %xmm0          /* vs u(c) */
    jae     .Lflat_one
    jp      .Lflat_one
    movsd   .Lc085(%rip), %xmm0
    subsd   %xmm3, %xmm0
    divsd   .Lc010(%rip), %xmm0
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm0
    movsd   .Lcone(%rip), %xmm6
    minsd   %xmm6, %xmm0            /* clamped to [0,1] */
    movsd   .Lc075(%rip), %xmm1
    subsd   %xmm5, %xmm1
    divsd   .Lc050(%rip), %xmm1
    minsd   %xmm6, %xmm1            /* capped at 1 */
    maxsd   %xmm1, %xmm0
    minsd   %xmm6, %xmm0
    jmp     .Lflat_store
.Lflat_one:
    movsd   .Lcone(%rip), %xmm0
.Lflat_store:
    movsd   %xmm0, S_COEF(%rbp)

    movq    S_DST(%rbp), %r13
    xorq    %r14, %r14
.Lvar_loop:
    leaq    (%r12,%r14,8), %rbx
    movsd   -112(%rbx), %xmm8       /* s0 */
    movsd   -56(%rbx),  %xmm9       /* s1 */
    movsd   (%rbx),     %xmm10      /* s2 */
    movsd   56(%rbx),   %xmm11      /* s3 */
    movsd   112(%rbx),  %xmm12      /* s4 */

    /* b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 -> xmm13 */
    movapd  %xmm8, %xmm0
    movapd  %xmm9, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm10, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lc13_12(%rip), %xmm0
    movapd  %xmm8, %xmm1
    movapd  %xmm9, %xmm2
    mulsd   .Lcfour(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movapd  %xmm10, %xmm2
    mulsd   .Lcthree(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .Lcquarter(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm13

    /* b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 -> xmm14 */
    movapd  %xmm9, %xmm0
    movapd  %xmm10, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm11, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lc13_12(%rip), %xmm0
    movapd  %xmm9, %xmm1
    subsd   %xmm11, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .Lcquarter(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm14

    /* b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 -> xmm15 */
    movapd  %xmm10, %xmm0
    movapd  %xmm11, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm12, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lc13_12(%rip), %xmm0
    movapd  %xmm10, %xmm1
    mulsd   .Lcthree(%rip), %xmm1
    movapd  %xmm11, %xmm2
    mulsd   .Lcfour(%rip), %xmm2
    subsd   %xmm2, %xmm1
    addsd   %xmm12, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .Lcquarter(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm15

    /* tau = |b1 - b3| */
    movapd  %xmm13, %xmm0
    subsd   %xmm15, %xmm0
    andpd   .Labsmask(%rip), %xmm0

    movsd   .Lc1em36(%rip), %xmm3
    movsd   .Lcone(%rip), %xmm4

    movapd  %xmm13, %xmm1
    addsd   %xmm3, %xmm1
    movapd  %xmm0, %xmm5
    divsd   %xmm1, %xmm5
    addsd   %xmm4, %xmm5            /* c1 */

    movapd  %xmm14, %xmm1
    addsd   %xmm3, %xmm1
    movapd  %xmm0, %xmm6
    divsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm6            /* c2 */

    movapd  %xmm15, %xmm1
    addsd   %xmm3, %xmm1
    movapd  %xmm0, %xmm7
    divsd   %xmm1, %xmm7
    addsd   %xmm4, %xmm7            /* c3 */

    /* -------------------- right-face value -------------------- */
    /* pr1 = (2 s0 - 7 s1 + 11 s2)/6 */
    movapd  %xmm8, %xmm0
    addsd   %xmm0, %xmm0
    movapd  %xmm9, %xmm1
    mulsd   .Lcseven(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm10, %xmm1
    mulsd   .Lceleven(%rip), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lcsixth(%rip), %xmm0
    movsd   %xmm0, S_TMP(%rbp)
    /* pr2 = (-s1 + 5 s2 + 2 s3)/6 */
    xorpd   %xmm1, %xmm1
    subsd   %xmm9, %xmm1
    movapd  %xmm10, %xmm2
    mulsd   .Lcfive(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movapd  %xmm11, %xmm2
    addsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .Lcsixth(%rip), %xmm1
    movsd   %xmm1, S_TMP2(%rbp)
    /* pr3 = (2 s2 + 5 s3 - s4)/6 -> xmm2 */
    movapd  %xmm10, %xmm2
    addsd   %xmm2, %xmm2
    movapd  %xmm11, %xmm3
    mulsd   .Lcfive(%rip), %xmm3
    addsd   %xmm3, %xmm2
    subsd   %xmm12, %xmm2
    mulsd   .Lcsixth(%rip), %xmm2
    /* weights 0.1 c1, 0.6 c2, 0.3 c3 */
    movapd  %xmm5, %xmm0
    mulsd   .Lcp1(%rip), %xmm0
    movapd  %xmm6, %xmm1
    mulsd   .Lcp6(%rip), %xmm1
    movapd  %xmm7, %xmm3
    mulsd   .Lcp3(%rip), %xmm3
    movapd  %xmm0, %xmm4
    addsd   %xmm1, %xmm4
    addsd   %xmm3, %xmm4            /* weight sum */
    mulsd   S_TMP(%rbp), %xmm0
    mulsd   S_TMP2(%rbp), %xmm1
    mulsd   %xmm2, %xmm3
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, S_VR(%rbp)

    /* -------------------- left-face value --------------------- */
    /* pl1 = (-s0 + 5 s1 + 2 s2)/6 */
    xorpd   %xmm0, %xmm0
    subsd   %xmm8, %xmm0
    movapd  %xmm9, %xmm1
    mulsd   .Lcfive(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm10, %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lcsixth(%rip), %xmm0
    movsd   %xmm0, S_TMP(%rbp)
    /* pl2 = (2 s1 + 5 s2 - s3)/6 */
    movapd  %xmm9, %xmm1
    addsd   %xmm1, %xmm1
    movapd  %xmm10, %xmm2
    mulsd   .Lcfive(%rip), %xmm2
    addsd   %xmm2, %xmm1
    subsd   %xmm11, %xmm1
    mulsd   .Lcsixth(%rip), %xmm1
    movsd   %xmm1, S_TMP2(%rbp)
    /* pl3 = (11 s2 - 7 s3 + 2 s4)/6 -> xmm2 */
    movapd  %xmm10, %xmm2
    mulsd   .Lceleven(%rip), %xmm2
    movapd  %xmm11, %xmm3
    mulsd   .Lcseven(%rip), %xmm3
    subsd   %xmm3, %xmm2
    movapd  %xmm12, %xmm3
    addsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   .Lcsixth(%rip), %xmm2
    /* weights 0.3 c1, 0.6 c2, 0.1 c3 */
    movapd  %xmm5, %xmm0
    mulsd   .Lcp3(%rip), %xmm0
    movapd  %xmm6, %xmm1
    mulsd   .Lcp6(%rip), %xmm1
    movapd  %xmm7, %xmm3
    mulsd   .Lcp1(%rip), %xmm3
    movapd  %xmm0, %xmm4
    addsd   %xmm1, %xmm4
    addsd   %xmm3, %xmm4
    mulsd   S_TMP(%rbp), %xmm0
    mulsd   S_TMP2(%rbp), %xmm1
    mulsd   %xmm2, %xmm3
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, S_VL(%rbp)

    /* ---------------- mix with the cell value ---------------- */
    movsd   S_COEF(%rbp), %xmm3
    movsd   .Lcone(%rip), %xmm4
    subsd   %xmm3, %xmm4
    movapd  %xmm10, %xmm5
    mulsd   %xmm4, %xmm5            /* (1-coef) s2 */
    movsd   S_VR(%rbp), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm5, %xmm0            /* vr */
    movsd   S_VL(%rbp), %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1            /* vl */

    /* monotonicity: (vr - s2)(s2 - vl) <= 0 -> both become s2 */
    movapd  %xmm0, %xmm2
    subsd   %xmm10, %xmm2
    movapd  %xmm10, %xmm6
    subsd   %xmm1, %xmm6
    mulsd   %xmm6, %xmm2
    xorpd   %xmm7, %xmm7
    comisd  %xmm7, %xmm2
    ja      .Lmono_ok
    movapd  %xmm10, %xmm0
    movapd  %xmm10, %xmm1
.Lmono_ok:
    cmpq    $0, S_SIDE(%rbp)
    jne     .Lstore_left
    movsd   %xmm0, (%r13,%r14,8)
    jmp     .Lvar_next
.Lstore_left:
    movsd   %xmm1, (%r13,%r14,8)
.Lvar_next:
    incq    %r14
    cmpq    $7, %r14
    jl      .Lvar_loop

    /* density and pressure floors */
    movsd   S_SMALLD(%rbp), %xmm0
    movsd   0(%r13), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 0(%r13)
    movsd   S_SMALLP(%rbp), %xmm0
    movsd   32(%r13), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%r13)

    jmp     *S_RET(%rbp)

    .size ni_faceflux, .-ni_faceflux

/* ---------------------------- constants ---------------------------- */
    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Lcone:      .double 1.0
.Lchalf:     .double 0.5
.Lcquarter:  .double 0.25
.Lcthree:    .double 3.0
.Lcfour:     .double 4.0
.Lcfive:     .double 5.0
.Lcseven:    .double 7.0
.Lceleven:   .double 11.0
.Lcsixth:    .double 0.16666666666666666666666666666667
.Lc13_12:    .double 1.08333333333333333333333333333333
.Lc085:      .double 0.85
.Lc075:      .double 0.75
.Lc010:      .double 0.10
.Lc050:      .double 0.50
.Lcp1:       .double 0.1
.Lcp3:       .double 0.3
.Lcp6:       .double 0.6
.Lc1em99:    .double 1e-99
.Lc1em36:    .double 1e-36
    .section .note.GNU-stack,"",@progbits
