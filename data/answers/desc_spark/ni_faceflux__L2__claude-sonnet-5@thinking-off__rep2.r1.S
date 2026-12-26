/* call-id: 625430 */
.text
.section .rodata
.align 16
.Labsmask:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.align 8
.Leta:       .double 1e-99
.Lone:       .double 1.0
.Lhalf:      .double 0.5
.Lc085:      .double 0.85
.Lc075:      .double 0.75
.Linv010:    .double 10.0
.Linv050:    .double 2.0
.Lc13_12:    .double 1.0833333333333333
.Lc1_4:      .double 0.25
.Leps36:     .double 1e-36
.Lg_p0:      .double 0.1
.Lg_p1:      .double 0.6
.Lg_p2:      .double 0.3
.Lg_m0:      .double 0.3
.Lg_m1:      .double 0.6
.Lg_m2:      .double 0.1
.Lc1_3:      .double 0.3333333333333333
.Lc7_6:      .double 1.1666666666666667
.Lc11_6:     .double 1.8333333333333333
.Lc1_6:      .double 0.16666666666666666
.Lc5_6:      .double 0.8333333333333334
.Lthree:     .double 3.0
.Lfour:      .double 4.0
.Lzero:      .double 0.0

.text
.globl ni_faceflux
.type ni_faceflux,@function

/*
Stack frame (relative to %rbp, rbp points at a fixed base below rsp-adjustments):

Fixed-size scratch area (below rbp, growing down), size FIXED_REGION.
Offsets are negative from rbp.

Layout:
  S_HYBRID   : 8   (long)
  S_TINY     : 8   (double)
  S_SMALLD   : 8
  S_SMALLP   : 8
  S_CVISC    : 8
  S_N        : 8   (long) copy of n
  S_QBASE    : 8   (pointer) = q
  S_SHOCKBASE: 8   (pointer) = shock
  S_FLUXBASE : 8   (pointer) = flux
  S_QPBASE   : 8   (pointer to dynamic array for Q+ , n+2 cells * 7 doubles)
  S_QMBASE   : 8   (pointer to dynamic array for Q- , n+2 cells * 7 doubles)
  S_FCBASE   : 8   (pointer to dynamic array for f_C, n+2 entries)
  S_SAVEDRSP : 8   (rsp value at entry to function body, after pushes, before any sub)

  Then various temporaries used inside loops (scalars):
  S_FC, S_OMFC, S_T0..S_T3, S_P1,S_P2,S_P3,S_M1,S_M2,S_M3
  S_PTR_M2,S_PTR_M1,S_PTR_0,S_PTR_P1,S_PTR_P2
  S_HFLAG
  S_VL (7 doubles), S_VR(7 doubles)
  S_FL(5),S_FR(5),S_UL(5),S_UR(5),S_USL(5),S_USR(5)
*/

.equ S_HYBRID,    -8
.equ S_TINY,       -16
.equ S_SMALLD,     -24
.equ S_SMALLP,     -32
.equ S_CVISC,      -40
.equ S_N,          -48
.equ S_QBASE,      -56
.equ S_SHOCKBASE,  -64
.equ S_FLUXBASE,   -72
.equ S_QPBASE,     -80
.equ S_QMBASE,     -88
.equ S_FCBASE,     -96
.equ S_SAVEDRSP,   -104

.equ S_FC,         -112
.equ S_OMFC,       -120
.equ S_T0,         -128
.equ S_T1,         -136
.equ S_T2,         -144
.equ S_T3,         -152
.equ S_P1,         -160
.equ S_P2,         -168
.equ S_P3,         -176
.equ S_M1,         -184
.equ S_M2,         -192
.equ S_M3,         -200
.equ S_PTR_M2,     -208
.equ S_PTR_M1,     -216
.equ S_PTR_0,      -224
.equ S_PTR_P1,     -232
.equ S_PTR_P2,     -240
.equ S_HFLAG,      -248

.equ S_VL,         -320   /* 7 doubles: -320..-264 */
.equ S_VR,         -384   /* 7 doubles: -384..-328 */
.equ S_FL,         -424   /* 5 doubles */
.equ S_FR,         -464
.equ S_UL,         -504
.equ S_UR,         -544
.equ S_USL,        -584
.equ S_USR,        -624
.equ S_WA,         -664   /* 3 doubles for artificial viscosity: rho,rho*u,E */
.equ S_WB,         -696

.equ FIXED_REGION, 1024

/* Compute pointer to cell index in Qbuf/Qpbuf style array (7 doubles per cell,
   cell index range -3..n+2 for q, stored at byte offset (idx+3)*56 from base).
   For arrays with cell range -1..n (n+2 entries), stored at (idx+1)*56 from base. */

ni_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Save incoming args before any stack manipulation */
    mov     %rdi, %r12          /* n */
    mov     %rsi, %r13          /* q */
    mov     %rdx, %r14          /* shock */
    mov     %r8,  %r15          /* flux */
    /* rcx = hybrid, xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc */

    mov     %rsp, %rax          /* rax = rsp right after pushes */

    sub     $FIXED_REGION, %rsp
    and     $-32, %rsp          /* align */
    mov     %rsp, %rbp
    add     $FIXED_REGION, %rbp /* rbp = base pointer for fixed negative offsets; actual
                                    usage below assumes rbp high enough that S_* (all
                                    negative, magnitude < FIXED_REGION) land within the
                                    FIXED_REGION block we reserved. */

    mov     %rax, S_SAVEDRSP(%rbp)
    mov     %rcx, S_HYBRID(%rbp)
    movsd   %xmm0, S_TINY(%rbp)
    movsd   %xmm1, S_SMALLD(%rbp)
    movsd   %xmm2, S_SMALLP(%rbp)
    movsd   %xmm3, S_CVISC(%rbp)
    mov     %r12, S_N(%rbp)
    mov     %r13, S_QBASE(%rbp)
    mov     %r14, S_SHOCKBASE(%rbp)
    mov     %r15, S_FLUXBASE(%rbp)

    /* Allocate dynamic arrays below rbp-FIXED_REGION:
       Qp, Qm: (n+2) cells * 7 doubles = (n+2)*56 bytes each
       Fc: (n+2) doubles = (n+2)*8 bytes
       all 32-byte aligned, with padding */

    mov     %r12, %rax
    add     $2, %rax
    mov     %rax, %rbx           /* rbx = n+2 */
    imul    $56, %rbx, %r9       /* r9 = bytes for one Q array */
    imul    $8, %rbx, %r10       /* r10 = bytes for Fc array */

    mov     %r9, %rax
    add     %r9, %rax
    add     %r10, %rax
    add     $63, %rax
    and     $-32, %rax
    sub     %rax, %rsp
    mov     %rsp, %rax           /* base of dynamic region */

    mov     %rax, S_QPBASE(%rbp)
    lea     (%rax,%r9), %rcx
    mov     %rcx, S_QMBASE(%rbp)
    lea     (%rcx,%r9), %rdx
    mov     %rdx, S_FCBASE(%rbp)

    /* ============ Pass 1: flatten coefficient f_C, C=-1..n ============ */
    /* Fc array indexed by (C+1), range 0..n+1 */
    mov     $-1, %r9
.Lf_loop:
    cmp     %r12, %r9
    jg      .Lf_done

    mov     S_QBASE(%rbp), %r13

    /* pressure at C-2, C-1, C, C+1, C+2 ; gamma at C ; vx at C, C+1 */
    mov     %r9, %rax
    sub     $2, %rax
    add     $3, %rax
    imul    $56, %rax, %rax
    movsd   32(%r13,%rax), %xmm0   /* p_{C-2} */

    mov     %r9, %rax
    sub     $1, %rax
    add     $3, %rax
    imul    $56, %rax, %rax
    movsd   32(%r13,%rax), %xmm1   /* p_{C-1} */

    mov     %r9, %rax
    add     $3, %rax
    imul    $56, %rax, %rax
    movsd   32(%r13,%rax), %xmm2   /* p_C */
    movsd   40(%r13,%rax), %xmm3   /* gamma_C */
    movsd   8(%r13,%rax), %xmm9    /* u_C */

    mov     %r9, %rax
    add     $1, %rax
    add     $3, %rax
    imul    $56, %rax, %rax
    movsd   32(%r13,%rax), %xmm4   /* p_{C+1} */
    movsd   8(%r13,%rax), %xmm10   /* u_{C+1} */

    mov     %r9, %rax
    add     $2, %rax
    add     $3, %rax
    imul    $56, %rax, %rax
    movsd   32(%r13,%rax), %xmm5   /* p_{C+2} */

    /* Delta p_C = |p_{C+1} - p_{C-1}| */
    movsd   %xmm4, %xmm6
    subsd   %xmm1, %xmm6
    andpd   .Labsmask(%rip), %xmm6   /* xmm6 = Delta p_C */

    /* denom = max(eta, |p_{C+2}-p_{C-2}|) */
    movsd   %xmm5, %xmm7
    subsd   %xmm0, %xmm7
    andpd   .Labsmask(%rip), %xmm7
    movsd   .Leta(%rip), %xmm8
    maxsd   %xmm8, %xmm7
    movsd   %xmm6, %xmm11
    divsd   %xmm7, %xmm11            /* xmm11 = b_C */

    /* Z_C = Delta p_C / (gamma_C * p_C) */
    movsd   %xmm3, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   %xmm6, %xmm13
    divsd   %xmm12, %xmm13           /* xmm13 = Z_C */

    /* a_C = clamp01((0.85 - b_C)/0.10) */
    movsd   .Lc085(%rip), %xmm14
    subsd   %xmm11, %xmm14
    mulsd   .Linv010(%rip), %xmm14
    xorpd   %xmm0, %xmm0
    maxsd   %xmm0, %xmm14
    movsd   .Lone(%rip), %xmm1
    minsd   %xmm1, %xmm14            /* xmm14 = a_C */

    /* t = clamp01((0.75 - Z_C)/0.5) */
    movsd   .Lc075(%rip), %xmm2
    subsd   %xmm13, %xmm2
    mulsd   .Linv050(%rip), %xmm2
    xorpd   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2
    minsd   %xmm1, %xmm2

    /* candidate = max(a_C, t) */
    movsd   %xmm14, %xmm4
    maxsd   %xmm2, %xmm4

    /* f_C = candidate if u_{C+1} < u_C else 1 */
    movsd   .Lone(%rip), %xmm6
    comisd  %xmm9, %xmm10            /* compare u_{C+1}(xmm10) with u_C(xmm9) */
    jae     .Lf_store                /* if u_{C+1} >= u_C -> keep f=1 */
    movsd   %xmm4, %xmm6
.Lf_store:
    mov     S_FCBASE(%rbp), %rdx
    mov     %r9, %rax
    add     $1, %rax
    lea     (%rdx,%rax,8), %rdx
    movsd   %xmm6, (%rdx)

    add     $1, %r9
    jmp     .Lf_loop
.Lf_done:

    /* ============ Pass 2: reconstruction, C=-1..n, 7 vars each ============ */
    mov     $-1, %r9
.Lrec_loop:
    cmp     %r12, %r9
    jg      .Lrec_done

    mov     S_FCBASE(%rbp), %rdx
    mov     %r9, %rax
    add     $1, %rax
    lea     (%rdx,%rax,8), %rdx
    movsd   (%rdx), %xmm0
    movsd   %xmm0, S_FC(%rbp)
    movsd   .Lone(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, S_OMFC(%rbp)

    mov     S_QBASE(%rbp), %r13

    mov     %r9, %r10
    sub     $2, %r10
    add     $3, %r10
    imul    $56, %r10, %r10
    add     %r13, %r10
    mov     %r10, S_PTR_M2(%rbp)

    mov     %r9, %r10
    sub     $1, %r10
    add     $3, %r10
    imul    $56, %r10, %r10
    add     %r13, %r10
    mov     %r10, S_PTR_M1(%rbp)

    mov     %r9, %r10
    add     $3, %r10
    imul    $56, %r10, %r10
    add     %r13, %r10
    mov     %r10, S_PTR_0(%rbp)

    mov     %r9, %r10
    add     $1, %r10
    add     $3, %r10
    imul    $56, %r10, %r10
    add     %r13, %r10
    mov     %r10, S_PTR_P1(%rbp)

    mov     %r9, %r10
    add     $2, %r10
    add     $3, %r10
    imul    $56, %r10, %r10
    add     %r13, %r10
    mov     %r10, S_PTR_P2(%rbp)

    /* destination offsets: index (C+1) in Qp/Qm arrays */
    mov     %r9, %r14
    add     $1, %r14
    imul    $56, %r14, %r14   /* byte offset within Qp/Qm array */

    xor     %rax, %rax
.Lvar_loop:
    cmp     $7, %rax
    jge     .Lvar_done

    mov     S_PTR_M2(%rbp), %r8
    movsd   (%r8,%rax,8), %xmm0
    mov     S_PTR_M1(%rbp), %r8
    movsd   (%r8,%rax,8), %xmm1
    mov     S_PTR_0(%rbp), %r8
    movsd   (%r8,%rax,8), %xmm2
    mov     S_PTR_P1(%rbp), %r8
    movsd   (%r8,%rax,8), %xmm3
    mov     S_PTR_P2(%rbp), %r8
    movsd   (%r8,%rax,8), %xmm4

    /* P1 = 1/3*q-2 - 7/6*q-1 + 11/6*q0 */
    movsd   %xmm0, %xmm5
    mulsd   .Lc1_3(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .Lc7_6(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc11_6(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, S_P1(%rbp)

    /* P2 = -1/6*q-1 + 5/6*q0 + 1/3*q1 */
    movsd   %xmm1, %xmm6
    mulsd   .Lc1_6(%rip), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lc5_6(%rip), %xmm7
    subsd   %xmm6, %xmm7
    movsd   %xmm3, %xmm6
    mulsd   .Lc1_3(%rip), %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, S_P2(%rbp)

    /* P3 = 1/3*q0 + 5/6*q1 - 1/6*q2 */
    movsd   %xmm2, %xmm6
    mulsd   .Lc1_3(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc5_6(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm4, %xmm7
    mulsd   .Lc1_6(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm6, S_P3(%rbp)

    /* M1 = -1/6*q-2 + 5/6*q-1 + 1/3*q0 */
    movsd   %xmm0, %xmm6
    mulsd   .Lc1_6(%rip), %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .Lc5_6(%rip), %xmm7
    subsd   %xmm6, %xmm7
    movsd   %xmm2, %xmm6
    mulsd   .Lc1_3(%rip), %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, S_M1(%rbp)

    /* M2 = 1/3*q-1 + 5/6*q0 - 1/6*q1 */
    movsd   %xmm1, %xmm6
    mulsd   .Lc1_3(%rip), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lc5_6(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc1_6(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm6, S_M2(%rbp)

    /* M3 = 11/6*q0 - 7/6*q1 + 1/3*q2 */
    movsd   %xmm2, %xmm6
    mulsd   .Lc11_6(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc7_6(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm4, %xmm7
    mulsd   .Lc1_3(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, S_M3(%rbp)

    /* beta1 = 13/12*(q-2 - 2q-1 + q0)^2 + 1/4*(q-2 - 4q-1 + 3q0)^2 */
    movsd   %xmm0, %xmm6
    subsd   %xmm1, %xmm6
    subsd   %xmm1, %xmm6
    addsd   %xmm2, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc13_12(%rip), %xmm6
    movsd   %xmm0, %xmm7
    movsd   %xmm1, %xmm8
    mulsd   .Lfour(%rip), %xmm8
    subsd   %xmm8, %xmm7
    movsd   %xmm2, %xmm8
    mulsd   .Lthree(%rip), %xmm8
    addsd   %xmm8, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .Lc1_4(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, S_T2(%rbp)        /* beta1 */

    /* beta2 = 13/12*(q-1 -2q0 + q1)^2 + 1/4*(q-1 - q1)^2 */
    movsd   %xmm1, %xmm7
    subsd   %xmm2, %xmm7
    subsd   %xmm2, %xmm7
    addsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .Lc13_12(%rip), %xmm7
    movsd   %xmm1, %xmm8
    subsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lc1_4(%rip), %xmm8
    addsd   %xmm8, %xmm7             /* beta2 in xmm7 */

    /* beta3 = 13/12*(q0 -2q1 +q2)^2 + 1/4*(3q0 -4q1 +q2)^2 */
    movsd   %xmm2, %xmm8
    subsd   %xmm3, %xmm8
    subsd   %xmm3, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lc13_12(%rip), %xmm8
    movsd   %xmm2, %xmm9
    mulsd   .Lthree(%rip), %xmm9
    movsd   %xmm3, %xmm10
    mulsd   .Lfour(%rip), %xmm10
    subsd   %xmm10, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .Lc1_4(%rip), %xmm9
    addsd   %xmm9, %xmm8              /* beta3 in xmm8 */

    /* tau5 = |beta1 - beta3| */
    movsd   S_T2(%rbp), %xmm6         /* beta1 */
    movsd   %xmm6, %xmm9
    subsd   %xmm8, %xmm9
    andpd   .Labsmask(%rip), %xmm9    /* tau5 */

    /* alpha_k = g_k * (1 + tau5/(beta_k+eps36)) for k=1,2,3 (beta1,beta2,beta3) */
    movsd   %xmm6, %xmm10
    addsd   .Leps36(%rip), %xmm10
    movsd   %xmm9, %xmm11
    divsd   %xmm10, %xmm11
    addsd   .Lone(%rip), %xmm11       /* factor1 */

    movsd   %xmm7, %xmm10
    addsd   .Leps36(%rip), %xmm10
    movsd   %xmm9, %xmm12
    divsd   %xmm10, %xmm12
    addsd   .Lone(%rip), %xmm12       /* factor2 */

    movsd   %xmm8, %xmm10
    addsd   .Leps36(%rip), %xmm10
    movsd   %xmm9, %xmm13
    divsd   %xmm10, %xmm13
    addsd   .Lone(%rip), %xmm13       /* factor3 */

    /* plus weights */
    movsd   .Lg_p0(%rip), %xmm0b_p0
    /* use plain regs instead to avoid naming issues */
.endm_dummy:
    movsd   .Lg_p0(%rip), %xmm14
    mulsd   %xmm11, %xmm14            /* alpha+_1 */
    movsd   .Lg_p1(%rip), %xmm15
    mulsd   %xmm12, %xmm15            /* alpha+_2 */
    movsd   .Lg_p2(%rip), %xmm0
    mulsd   %xmm13, %xmm0             /* alpha+_3 */

    movsd   %xmm14, %xmm1
    addsd   %xmm15, %xmm1
    addsd   %xmm0, %xmm1              /* sum+ */

    divsd   %xmm1, %xmm14
    divsd   %xmm1, %xmm15
    divsd   %xmm1, %xmm0              /* omega+_1,2,3 */

    movsd   S_P1(%rbp), %xmm2
    mulsd   %xmm14, %xmm2
    movsd   S_P2(%rbp), %xmm3
    mulsd   %xmm15, %xmm3
    movsd   S_P3(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2              /* sum omega+ * P_k */

    movsd   S_FC(%rbp), %xmm5
    mulsd   %xmm5, %xmm2
    mov     S_PTR_0(%rbp), %r8
    movsd   (%r8,%rax,8), %xmm6       /* q0 */
    movsd   S_OMFC(%rbp), %xmm7
    movsd   %xmm6, %xmm8
    mulsd   %xmm7, %xmm8
    addsd   %xmm8, %xmm2              /* q+_C result in xmm2 */

    /* minus weights */
    movsd   .Lg_m0(%rip), %xmm9
    mulsd   %xmm11, %xmm9
    movsd   .Lg_m1(%rip), %xmm10
    mulsd   %xmm12, %xmm10
    movsd   .Lg_m2(%rip), %xmm13b
.endm_dummy2:
    movsd   .Lg_m2(%rip), %xmm1
    mulsd   %xmm13, %xmm1

    movsd   %xmm9, %xmm3
    addsd   %xmm10, %xmm3
    addsd   %xmm1, %xmm3              /* sum- */

    divsd   %xmm3, %xmm9
    divsd   %xmm3, %xmm10
    divsd   %xmm3, %xmm1              /* omega-_1,2,3 */

    movsd   S_M1(%rbp), %xmm4b
.endm_dummy3:
    movsd   S_M1(%rbp), %xmm4
    mulsd   %xmm9, %xmm4
    movsd   S_M2(%rbp), %xmm8
    mulsd   %xmm10, %xmm8
    movsd   S_M3(%rbp), %xmm13
    mulsd   %xmm1, %xmm13
    addsd   %xmm8, %xmm4
    addsd   %xmm13, %xmm4             /* sum omega- * M_k */

    movsd   S_FC(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    movsd   S_OMFC(%rbp), %xmm7
    movsd   %xmm6, %xmm8
    mulsd   %xmm7, %xmm8
    addsd   %xmm8, %xmm4               /* q-_C result in xmm4 */

    /* monotonicity check: if (qp - q0)*(q0 - qm) <= 0, both -> q0 */
    movsd   %xmm2, %xmm10
    subsd   %xmm6, %xmm10
    movsd   %xmm6, %xmm11
    subsd   %xmm4, %xmm11
    mulsd   %xmm11, %xmm10
    xorpd   %xmm12, %xmm12
    comisd  %xmm12, %xmm10
    ja      .Lmono_ok
    movsd   %xmm6, %xmm2
    movsd   %xmm6, %xmm4
.Lmono_ok:
    mov     S_QPBASE(%rbp), %r8
    movsd   %xmm2, (%r8,%r14,1,8*0)
    lea     (%r8,%r14), %r8
    movsd   %xmm2, (%r8,%rax,8)
    mov     S_QMBASE(%rbp), %r8
    lea     (%r8,%r14), %r8
    movsd   %xmm4, (%r8,%rax,8)

    add     $1, %rax
    jmp     .Lvar_loop
.Lvar_done:
    add     $1, %r9
    jmp     .Lrec_loop
.Lrec_done:

    /* ============ Pass 3: face loop, f = 0..n ============ */
    mov     S_QBASE(%rbp), %r13
    mov     S_QPBASE(%rbp), %rbx     /* base for Q+ array, index by (C+1)*56 */
    mov     S_QMBASE(%rbp), %r12b_unused
.endm_dummy4:
    mov     S_QMBASE(%rbp), %r14     /* base for Q- array */
    mov     S_SHOCKBASE(%rbp), %r10
    mov     S_FLUXBASE(%rbp), %r11
    mov     S_N(%rbp), %r9           /* restore n into r9 (was clobbered as loop var; use new reg) */

    xor     %rcx, %rcx                /* face index f */
.Lface_loop:
    cmp     %r9, %rcx
    jg      .Lface_done

    /* Q+ of cell A = f-1 : index (A+1)=f in Qp array */
    mov     %rcx, %rax
    imul    $56, %rax, %rax
    lea     (%rbx,%rax), %r8          /* pointer to VL = Qp[f] */

    /* Q- of cell B = f : index (B+1)=f+1 in Qm array */
    mov     %rcx, %rax
    add     $1, %rax
    imul    $56, %rax, %rax
    lea     (%r14,%rax), %rsi         /* pointer to VR = Qm[f+1] */

    xor     %rdx, %rdx
.Lcopyloop:
    cmp     $7, %rdx
    jge     .Lcopydone
    movsd   (%r8,%rdx,8), %xmm0
    lea     S_VL(%rbp,%rdx,8), %rdi
    movsd   %xmm0, (%rdi)
    movsd   (%rsi,%rdx,8), %xmm0
    lea     S_VR(%rbp,%rdx,8), %rdi
    movsd   %xmm0, (%rdi)
    add     $1, %rdx
    jmp     .Lcopyloop
.Lcopydone:

    /* clamp density and pressure to smalldens/smallpres */
    movsd   S_VL(%rbp), %xmm0
    movsd   S_SMALLD(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, S_VL(%rbp)
    movsd   S_VL+32(%rbp), %xmm0
    movsd   S_SMALLP(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, S_VL+32(%rbp)

    movsd   S_VR(%rbp), %xmm0
    movsd   S_SMALLD(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, S_VR(%rbp)
    movsd   S_VR+32(%rbp), %xmm0
    movsd   S_SMALLP(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, S_VR+32(%rbp)

    /* H flag: shock[f-1+1] or shock[f+1] -> shock array index (cell+1), cell A=f-1 idx f;
       cell B=f idx f+1 */
    mov     (%r10,%rcx,8), %rax        /* shock at index f = cell (f-1) */
    mov     %rcx, %rdx
    add     $1, %rdx
    mov     (%r10,%rdx,8), %rdx        /* shock at index f+1 = cell f */
    or      %rdx, %rax
    mov     %rax, S_HFLAG(%rbp)

    /* check tiny-violation on rho_L,p_L,rho_R,p_R */
    movsd   S_TINY(%rbp), %xmm14
    xorpd   %xmm15, %xmm15
    xor     %r8, %r8

    movsd   S_VL(%rbp), %xmm1
    comisd  %xmm15, %xmm1
    jbe     .Lchk2
    comisd  %xmm14, %xmm1
    jae     .Lchk2
    mov     $1, %r8
.Lchk2:
    movsd   S_VL+32(%rbp), %xmm1
    comisd  %xmm15, %xmm1
    jbe     .Lchk3
    comisd  %xmm14, %xmm1
    jae     .Lchk3
    mov     $1, %r8
.Lchk3:
    movsd   S_VR(%rbp), %xmm1
    comisd  %xmm15, %xmm1
    jbe     .Lchk4
    comisd  %xmm14, %xmm1
    jae     .Lchk4
    mov     $1, %r8
.Lchk4:
    movsd   S_VR+32(%rbp), %xmm1
    comisd  %xmm15, %xmm1
    jbe     .Lchkdone
    comisd  %xmm14, %xmm1
    jae     .Lchkdone
    mov     $1, %r8
.Lchkdone:

    /* Prepare zero flux (5 doubles) at S_FOUT via reuse of S_UL area; we use a scratch
       location S_USR as temp output accumulator before adding viscosity. We'll just
       keep a 5-double "FOUT" buffer reusing S_USR+... Actually define separate buffer. */

    cmp     $1, %r8
    je      .Lzero_riemann

    /* -------- full Riemann solve -------- */
    movsd   S_VL(%rbp), %xmm0
    movsd   S_VL+32(%rbp), %xmm1
    movsd   S_VL+40(%rbp), %xmm2        /* gamma_L */
    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    divsd   %xmm0, %xmm3
    sqrtsd  %xmm3, %xmm3
    movsd   %xmm3, S_T0(%rbp)           /* c_L */

    movsd   S_VR(%rbp), %xmm0
    movsd   S_VR+32(%rbp), %xmm1
    movsd   S_VR+40(%rbp), %xmm2        /* gamma_R */
    movsd   %xmm2, %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm0, %xmm4
    sqrtsd  %xmm4, %xmm4
    movsd   %xmm4, S_T1(%rbp)           /* c_R */

    movsd   S_VL+8(%rbp), %xmm5         /* u_L */
    movsd   S_T0(%rbp), %xmm6           /* c_L */
    movsd   %xmm5, %xmm7
    subsd   %xmm6, %xmm7                /* u_L - c_L */
    movsd   S_VR+8(%rbp), %xmm8         /* u_R */
    movsd   S_T1(%rbp), %xmm9           /* c_R */
    movsd   %xmm8, %xmm10
    subsd   %xmm9, %xmm10               /* u_R - c_R */
    movsd   %xmm7, %xmm11
    minsd   %xmm10, %xmm11
    movsd   %xmm11, S_T2(%rbp)          /* S_L */

    movsd   %xmm5, %xmm12
    addsd   %xmm6, %xmm12               /* u_L + c_L */
    movsd   %xmm8, %xmm13
    addsd   %xmm9, %xmm13               /* u_R + c_R */
    movsd   %xmm12, %xmm14
    maxsd   %xmm13, %xmm14
    movsd   %xmm14, S_T3(%rbp)          /* S_R */

    /* q* = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd   S_VR(%rbp), %xmm0           /* rhoR */
    movsd   S_VR+8(%rbp), %xmm1         /* uR */
    movsd   S_T3(%rbp), %xmm2           /* SR */
    movsd   %xmm2, %xmm3
    subsd   %xmm1, %xmm3                /* SR - uR */
    movsd   %xmm0, %xmm4
    mulsd   %xmm1, %xmm4
    mulsd   %xmm3, %xmm4                /* rhoR*uR*(SR-uR) */

    movsd   S_VL(%rbp), %xmm5           /* rhoL */
    movsd   S_VL+8(%rbp), %xmm6         /* uL */
    movsd   S_T2(%rbp), %xmm7           /* SL */
    movsd   %xmm7, %xmm8
    subsd   %xmm6, %xmm8                /* SL - uL */
    movsd   %xmm5, %xmm9
    mulsd   %xmm6, %xmm9
    mulsd   %xmm8, %xmm9                /* rhoL*uL*(SL-uL) */

    subsd   %xmm9, %xmm4
    movsd   S_VL+32(%rbp), %xmm10       /* pL */
    addsd   %xmm10, %xmm4
    movsd   S_VR+32(%rbp), %xmm11       /* pR */
    subsd   %xmm11, %xmm4                /* numerator */

    movsd   %xmm0, %xmm12
    mulsd   %xmm3, %xmm12                /* rhoR*(SR-uR) */
    movsd   %xmm5, %xmm13
    mulsd   %xmm8, %xmm13                /* rhoL*(SL-uL) */
    subsd   %xmm13, %xmm12               /* denominator */

    movsd   %xmm4, %xmm14
    divsd   %xmm12, %xmm14
    movsd   %xmm14, S_T0(%rbp)           /* q* overwritten c_L slot, fine since c_L no longer needed except via SL/SR already stored */

    /* p* = rhoL*NL*(q*-uL)+pL, NL = SL - uL = xmm8 */
    movsd   %xmm14, %xmm0
    subsd   %xmm6, %xmm0                 /* q* - uL */
    mulsd   %xmm8, %xmm0                  /* NL*(q*-uL) */
    mulsd   %xmm5, %xmm0                  /* rhoL*NL*(q*-uL) */
    addsd   %xmm10, %xmm0                 /* + pL */
    movsd   %xmm0, S_T1(%rbp)             /* p* (overwrites c_R slot, also fine) */

    /* ---- Build F_L, U_L from VL ---- */
    movsd   S_VL(%rbp), %xmm0            /* rho */
    movsd   S_VL+8(%rbp), %xmm1          /* u */
    movsd   S_VL+16(%rbp), %xmm2         /* v */
    movsd   S_VL+24(%rbp), %xmm3         /* w */
    movsd   S_VL+32(%rbp), %xmm4         /* p */
    movsd   S_VL+48(%rbp), %xmm5         /* eps */

    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6                 /* rho*u */
    movsd   %xmm6, S_FL(%rbp)            /* F_L[0] = rho*u */
    movsd   %xmm6, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm4, %xmm7
    movsd   %xmm7, S_FL+8(%rbp)          /* F_L[1] = rho*u*u+p */
    movsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, S_FL+16(%rbp)         /* F_L[2] = rho*u*v */
    movsd   %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, S_FL+24(%rbp)         /* F_L[3] = rho*u*w */

    movsd   %xmm1, %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm3, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8                 /* |u|^2 */
    mulsd   %xmm0, %xmm8
    mulsd   .Lhalf(%rip), %xmm8
    addsd   %xmm5, %xmm8                 /* E_L */
    movsd   %xmm8, S_UL+32(%rbp)
    movsd   %xmm0, S_UL(%rbp)
    movsd   %xmm6, S_UL+8(%rbp)
    movsd   %xmm0, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, S_UL+16(%rbp)
    movsd   %xmm0, %xmm9
    mulsd   %xmm3, %xmm9
    movsd   %xmm9, S_UL+24(%rbp)

    movsd   %xmm8, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, S_FL+32(%rbp)         /* F_L[4] = (E+p)*u */

    /* ---- Build F_R, U_R from VR ---- */
    movsd   S_VR(%rbp), %xmm0
    movsd   S_VR+8(%rbp), %xmm1
    movsd   S_VR+16(%rbp), %xmm2
    movsd   S_VR+24(%rbp), %xmm3
    movsd   S_VR+32(%rbp), %xmm4
    movsd   S_VR+48(%rbp), %xmm5

    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, S_FR(%rbp)
    movsd   %xmm6, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   %xmm4, %xmm7
    movsd   %xmm7, S_FR+8(%rbp)
    movsd   %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, S_FR+16(%rbp)
    movsd   %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, S_FR+24(%rbp)

    movsd   %xmm1, %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm3, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm0, %xmm8
    mulsd   .Lhalf(%rip), %xmm8
    addsd   %xmm5, %xmm8                 /* E_R */
    movsd   %xmm8, S_UR+32(%rbp)
    movsd   %xmm0, S_UR(%rbp)
    movsd   %xmm6, S_UR+8(%rbp)
    movsd   %xmm0, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, S_UR+16(%rbp)
    movsd   %xmm0, %xmm9
    mulsd   %xmm3, %xmm9
    movsd   %xmm9, S_UR+24(%rbp)

    movsd   %xmm8, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, S_FR+32(%rbp)         /* F_R[4] */

    /* ---- Build U*_L ---- */
    /* NL = SL - uL already in some reg but recompute from memory to be safe */
    movsd   S_T2(%rbp), %xmm0            /* SL */
    movsd   S_VL+8(%rbp), %xmm1          /* uL */
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2                 /* NL */
    movsd   S_T0(%rbp), %xmm3            /* q* */
    movsd   %xmm0, %xmm4
    subsd   %xmm3, %xmm4                 /* DL = SL - q* */

    movsd   S_VL(%rbp), %xmm5            /* rhoL */
    movsd   %xmm5, %xmm6
    mulsd   %xmm2, %xmm6
    divsd   %xmm4, %xmm6                 /* rhoL*NL/DL */
    movsd   %xmm6, S_USL(%rbp)
    movsd   %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, S_USL+8(%rbp)

    movsd   S_VL+16(%rbp), %xmm8         /* vL */
    movsd   %xmm5, %xmm9
    mulsd   %xmm8, %xmm9
    mulsd   %xmm2, %xmm9
    divsd   %xmm4, %xmm9
    movsd   %xmm9, S_USL+16(%rbp)

    movsd   S_VL+24(%rbp), %xmm10        /* wL */
    movsd   %xmm5, %xmm11
    mulsd   %xmm10, %xmm11
    mulsd   %xmm2, %xmm11
    divsd   %xmm4, %xmm11
    movsd   %xmm11, S_USL+24(%rbp)

    movsd   S_UL+32(%rbp), %xmm12        /* E_L */
    movsd   %xmm12, %xmm13
    mulsd   %xmm2, %xmm13                /* E_L*NL */
    movsd   S_T1(%rbp), %xmm14           /* p* */
    movsd   %xmm14, %xmm15
    mulsd   %xmm3, %xmm15                /* p* * q* */
    addsd   %xmm15, %xmm13
    movsd   S_VL+32(%rbp), %xmm0b_pl
.Lskip_a:
    movsd   S_VL+32(%rbp), %xmm0
    movsd   %xmm0, %xmm15
    mulsd   %xmm1, %xmm15                /* pL*uL */
    subsd   %xmm15, %xmm13
    divsd   %xmm4, %xmm13
    movsd   %xmm13, S_USL+32(%rbp)

    /* ---- Build U*_R ---- */
    movsd   S_T3(%rbp), %xmm0            /* SR */
    movsd   S_VR+8(%rbp), %xmm1          /* uR */
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2                 /* NR */
    movsd   S_T0(%rbp), %xmm3            /* q* */
    movsd   %xmm0, %xmm4
    subsd   %xmm3, %xmm4                 /* DR = SR - q* */

    movsd   S_VR(%rbp), %xmm5            /* rhoR */
    movsd   %xmm5, %xmm6
    mulsd   %xmm2, %xmm6
    divsd   %xmm4, %xmm6
    movsd   %xmm6, S_USR(%rbp)
    movsd   %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, S_USR+8(%rbp)

    movsd   S_VR+16(%rbp), %xmm8
    movsd   %xmm5, %xmm9
    mulsd   %xmm8, %xmm9
    mulsd   %xmm2, %xmm9
    divsd   %xmm4, %xmm9
    movsd   %xmm9, S_USR+16(%rbp)

    movsd   S_VR+24(%rbp), %xmm10
    movsd   %xmm5, %xmm11
    mulsd   %xmm10, %xmm11
    mulsd   %xmm2, %xmm11
    divsd   %xmm4, %xmm11
    movsd   %xmm11, S_USR+24(%rbp)

    movsd   S_UR+32(%rbp), %xmm12
    movsd   %xmm12, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   S_T1(%rbp), %xmm14
    movsd   %xmm14, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm13
    movsd   S_VR+32(%rbp), %xmm0
    movsd   %xmm0, %xmm15
    mulsd   %xmm1, %xmm15
    subsd   %xmm15, %xmm13
    divsd   %xmm4, %xmm13
    movsd   %xmm13, S_USR+32(%rbp)

    /* ---- select flux based on HLLC rules or hybrid HLL ---- */
    mov     S_HYBRID(%rbp), %rax
    test    %rax, %rax
    jz      .Lhllc
    mov     S_HFLAG(%rbp), %rax
    test    %rax, %rax
    jz      .Lhllc

    /* hybrid HLL branch */
    movsd   S_T2(%rbp), %xmm0            /* SL */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .Lhll_notSLpos
    /* SL > 0 -> F = F_L */
    xor     %rdx, %rdx
.Lhll_copyFL:
    cmp     $5, %rdx
    jge     .Lhll_done
    movsd   S_FL(%rbp,%rdx,8), %xmm2
    lea     S_USL(%rbp,%rdx,8), %rdi      /* reuse buffer? We'll write directly to flux below instead */
    jmp     .Lhll_store_common
.Lhll_notSLpos:
    movsd   S_T3(%rbp), %xmm3            /* SR */
    comisd  %xmm1, %xmm3
    jae     .Lhll_middle
    /* SR < 0 -> F = F_R */
    xor     %rdx, %rdx
.Lhll_copyFR:
    cmp     $5, %rdx
    jge     .Lhll_done
    movsd   S_FR(%rbp,%rdx,8), %xmm2
    jmp     .Lhll_store_common2
.Lhll_middle:
    /* (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd   S_T3(%rbp), %xmm10           /* SR */
    movsd   S_T2(%rbp), %xmm11           /* SL */
    movsd   %xmm10, %xmm12
    subsd   %xmm11, %xmm12               /* SR-SL */
    xor     %rdx, %rdx
.Lhll_mid_loop:
    cmp     $5, %rdx
    jge     .Lhll_done
    movsd   S_FL(%rbp,%rdx,8), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   S_FR(%rbp,%rdx,8), %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movsd   S_UR(%rbp,%rdx,8), %xmm2
    movsd   S_UL(%rbp,%rdx,8), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm10, %xmm2
    mulsd   %xmm11, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm12, %xmm0
    lea     (%r11), %rdi
    mov     %rcx, %rax
    imul    $5, %rax, %rax
    add     %rax, %rdi
    movsd   %xmm0, (%rdi,%rdx,8)
    add     $1, %rdx
    jmp     .Lhll_mid_loop
.Lhll_copyFL2:
    jmp     .Lhll_done
.Lhll_store_common:
    lea     (%r11), %rdi
    mov     %rcx, %rax
    imul    $5, %rax, %rax
    add     %rax, %rdi
    movsd   %xmm2, (%rdi,%rdx,8)
    add     $1, %rdx
    jmp     .Lhll_copyFL
.Lhll_store_common2:
    lea     (%r11), %rdi
    mov     %rcx, %rax
    imul    $5, %rax, %rax
    add     %rax, %rdi
    movsd   %xmm2, (%rdi,%rdx,8)
    add     $1, %rdx
    jmp     .Lhll_copyFR
.Lhll_done:
    jmp     .Lriemann_flux_done

.Lhllc:
    movsd   S_T2(%rbp), %xmm0            /* SL */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jl      .Lhllc_SLneg
    /* SL >= 0 -> F = F_L */
    xor     %rdx, %rdx
.Lhllc_copyFL:
    cmp     $5, %rdx
    jge     .Lriemann_flux_done
    movsd   S_FL(%rbp,%rdx,8), %xmm2
    lea     (%r11), %rdi
    mov     %rcx, %rax
    imul    $5, %rax, %rax
    add     %rax, %rdi
    movsd   %xmm2, (%rdi,%rdx,8)
    add     $1, %rdx
    jmp     .Lhllc_copyFL
.Lhllc_SLneg:
    movsd   S_T0(%rbp), %xmm3            /* q* */
    comisd  %xmm1, %xmm3
    jl      .Lhllc_qneg
    /* q* >= 0 -> F = F_L + S_L*(U*_L - U_L) */
    movsd   S_T2(%rbp), %xmm10           /* SL */
    xor     %rdx, %rdx
.Lhllc_mid1:
    cmp     $5, %rdx
    jge     .Lriemann_flux_done
    movsd   S_USL(%rbp,%rdx,8), %xmm0
    movsd   S_UL(%rbp,%rdx,8), %xmm1b
    movsd   S_UL(%rbp,%rdx,8), %xmm2b2
.Lhllc_dummy:
    movsd   S_UL(%rbp,%rdx,8), %xmm4
    subsd   %xmm4, %xmm0
    mulsd   %xmm10, %xmm0
    movsd   S_FL(%rbp,%rdx,8), %xmm5
    addsd   %xmm5, %xmm0
    lea     (%r11), %rdi
    mov     %rcx, %rax
    imul    $5, %rax, %rax
    add     %rax, %rdi
    movsd   %xmm0, (%rdi,%rdx,8)
    add     $1, %rdx
    jmp     .Lhllc_mid1
.Lhllc_qneg:
    movsd   S_T3(%rbp), %xmm6            /* SR */
    comisd  %xmm1, %xmm6
    jl      .Lhllc_SRneg
    /* S_R >= 0 -> F = F_R + S_R*(U*_R - U_R) */
    movsd   S_T3(%rbp), %xmm10
    xor     %rdx, %rdx
.Lhllc_mid2:
    cmp     $5, %rdx
    jge     .Lriemann_flux_done
    movsd   S_USR(%rbp,%rdx,8), %xmm0
    movsd   S_UR(%rbp,%rdx,8), %xmm4
    subsd   %xmm4, %xmm0
    mulsd   %xmm10, %xmm0
    movsd   S_FR(%rbp,%rdx,8), %xmm5
    addsd   %xmm5, %xmm0
    lea     (%r11), %rdi
    mov     %rcx, %rax
    imul    $5, %rax, %rax
    add     %rax, %rdi
    movsd   %xmm0, (%rdi,%rdx,8)
    add     $1, %rdx
    jmp     .Lhllc_mid2
.Lhllc_SRneg:
    /* F = F_R */
    xor     %rdx, %rdx
.Lhllc_copyFR:
    cmp     $5, %rdx
    jge     .Lriemann_flux_done
    movsd   S_FR(%rbp,%rdx,8), %xmm2
    lea     (%r11), %rdi
    mov     %rcx, %rax
    imul    $5, %rax, %rax
    add     %rax, %rdi
    movsd   %xmm2, (%rdi,%rdx,8)
    add     $1, %rdx
    jmp     .Lhllc_copyFR

.Lriemann_flux_done:
    jmp     .Lvisc

.Lzero_riemann:
    xor     %rdx, %rdx
.Lzero_loop:
    cmp     $5, %rdx
    jge     .Lvisc
    lea     (%r11), %rdi
    mov     %rcx, %rax
    imul    $5, %rax, %rax
    add     %rax, %rdi
    movsd   .Lzero(%rip), %xmm0
    movsd   %xmm0, (%rdi,%rdx,8)
    add     $1, %rdx
    jmp     .Lzero_loop

.Lvisc:
    /* Artificial viscosity from unreconstructed cells A=f-1, B=f */
    /* nu = Cvisc * max(uA - uB, 0) */
    mov     %rcx, %rax                    /* f */
    add     $3, %rax
    sub     $1, %rax                      /* (f-1)+3 */
    imul    $56, %rax, %rax
    lea     (%r13,%rax), %r8              /* pointer to cell A in q */

    mov     %rcx, %rax
    add     $3, %rax
    imul    $56, %rax, %rax
    lea     (%r13,%rax), %r9b_ptrB
.Lsetb:
    mov     %rcx, %rax
    add     $3, %rax
    imul    $56, %rax, %rax
    lea     (%r13,%rax), %rdi             /* pointer to cell B in q */

    movsd   (%r8), %xmm0                  /* rhoA */
    movsd   8(%r8), %xmm1                 /* uA */
    movsd   16(%r8), %xmm2                /* vA */
    movsd   24(%r8), %xmm3                /* wA */
    movsd   48(%r8), %xmm4                /* epsA */

    movsd   (%rdi), %xmm5                 /* rhoB */
    movsd   8(%rdi), %xmm6                /* uB */
    movsd   16(%rdi), %xmm7                /* vB */
    movsd   24(%rdi), %xmm8                /* wB */
    movsd   48(%rdi), %xmm9                 /* epsB */

    movsd   %xmm1, %xmm10
    subsd   %xmm6, %xmm10                  /* uA-uB */
    xorpd   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10                 /* max(uA-uB,0) */
    movsd   S_CVISC(%rbp), %xmm12
    mulsd   %xmm12, %xmm10                 /* nu */

    /* W_A = (rhoA, rhoA*uA, E_A) ; E_A = 0.5*rhoA*|uA|^2+epsA */
    movsd   %xmm1, %xmm13
    mulsd   %xmm1, %xmm13
    movsd   %xmm2, %xmm14
    mulsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm3, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm0, %xmm13
    mulsd   .Lhalf(%rip), %xmm13
    addsd   %xmm4, %xmm13                  /* E_A */

    movsd   %xmm6, %xmm15
    mulsd   %xmm6, %xmm15
    movsd   %xmm7, %xmm0b
.Luse_regs:
    movsd   %xmm7, %xmm4b2
.Lnop1:
    /* compute |uB|^2 using fresh regs since xmm0 holds rhoA value we still need? we already used xmm0 for rhoA mul; recompute from memory */
    movsd   (%r8), %xmm0                   /* rhoA reload */
    movsd   (%rdi), %xmm1b
.Lnop2:
    movsd   (%rdi), %xmm2b3
.Lnop3:
    /* Simplify: recompute everything fresh with distinct names to avoid confusion */
    movsd   (%rdi), %xmm1                  /* rhoB */
    movsd   8(%rdi), %xmm2                 /* uB */
    movsd   16(%rdi), %xmm3                /* vB */
    movsd   24(%rdi), %xmm5                /* wB */
    movsd   48(%rdi), %xmm6                /* epsB */

    movsd   %xmm2, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm3, %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm5, %xmm8
    mulsd   %xmm5, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   %xmm1, %xmm7
    mulsd   .Lhalf(%rip), %xmm7
    addsd   %xmm6, %xmm7                   /* E_B */

    /* W_A components: rhoA (xmm0 reloaded), rhoA*uA, E_A(xmm13) */
    movsd   (%r8), %xmm0                   /* rhoA */
    movsd   8(%r8), %xmm9                  /* uA */
    movsd   %xmm0, %xmm10b
.Lnop4:
    movsd   %xmm0, %xmm4
    mulsd   %xmm9, %xmm4                   /* rhoA*uA */

    /* W_B components */
    movsd   %xmm1, %xmm1b4
.Lnop5:
    movsd   %xmm1, %xmm3b4
.Lnop6:
    movsd   %xmm1, %xmm11
    mulsd   %xmm2, %xmm11                  /* rhoB*uB */

    /* diff = W_A - W_B for component0 (rho), component1 (rho*u), component4 (E) */
    movsd   %xmm0, %xmm12b
.Lnop7:
    movsd   %xmm0, %xmm14
    subsd   %xmm1, %xmm14                   /* rhoA-rhoB */
    movsd   %xmm4, %xmm15
    subsd   %xmm11, %xmm15                  /* rhoA*uA - rhoB*uB */
    movsd   %xmm13, %xmm9
    subsd   %xmm7, %xmm9                    /* E_A - E_B */

    /* recompute nu fresh (xmm10 may have been clobbered) */
    movsd   8(%r8), %xmm0
    movsd   8(%rdi), %xmm1
    subsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   S_CVISC(%rbp), %xmm1
    mulsd   %xmm1, %xmm0                     /* nu */

    mulsd   %xmm0, %xmm14                    /* nu*(rhoA-rhoB) */
    mulsd   %xmm0, %xmm15                    /* nu*(rhoA*uA-rhoB*uB) */
    mulsd   %xmm0, %xmm9                      /* nu*(E_A-E_B) */

    lea     (%r11), %rdi2
.Laddvisc:
    mov     %rcx, %rax
    imul    $5, %rax, %rax
    lea     (%r11,%rax,8), %rdi

    movsd   (%rdi), %xmm2
    addsd   %xmm14, %xmm2
    movsd   %xmm2, (%rdi)

    movsd   8(%rdi), %xmm2
    addsd   %xmm15, %xmm2
    movsd   %xmm2, 8(%rdi)

    movsd   32(%rdi), %xmm2
    addsd   %xmm9, %xmm2
    movsd   %xmm2, 32(%rdi)

    add     $1, %rcx
    jmp     .Lface_loop
.Lface_done:

    /* restore stack and return */
    mov     S_SAVEDRSP(%rbp), %rax
    mov     %rax, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size ni_faceflux, .-ni_faceflux
