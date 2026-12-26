/*  spark_faceflux -- x86-64 assembly (GNU assembler, AT&T syntax, SysV ABI)
 *
 *  void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux);
 *
 *  q[7*(i+4)+v]  : cell i, v = 0..6  (rho,u,v,w,p,gamma,eint)
 *  shock[i+1]    : shock flag of cell i (-1 <= i <= n)   stored at sbase+8*i
 *  flux[5*f+v]   : face f, v = 0..4   (mass, px, py, pz, energy)
 *
 *  Only scalar SSE* instructions are used; no external calls.
 */

        .equ    PREVR,   0x040      /* saved right-face state of cell c-1 (R state at face c) */
        .equ    CURL,    0x080      /* left-face state of cell c  (L state at face c) */
        .equ    CURR,    0x0C0      /* right-face state of cell c */
        .equ    UL,      0x100
        .equ    UR,      0x140
        .equ    FL,      0x180
        .equ    FR,      0x1C0
        .equ    US,      0x200      /* star state */
        .equ    FS,      0x240      /* resulting face flux (Riemann part) */
        .equ    TCsL,    0x280
        .equ    TCsR,    0x288
        .equ    TSL,     0x290
        .equ    TSR,     0x298
        .equ    Tqs,     0x2A0
        .equ    Tps,     0x2A8
        .equ    Tcoef,   0x2B0
        .equ    Tone,    0x2B8
        .equ    Tb1,     0x2C0
        .equ    Tb2,     0x2C8
        .equ    Tb3,     0x2D0
        .equ    Tc1,     0x2D8
        .equ    Tc2,     0x2E0
        .equ    Tc3,     0x2E8
        .equ    Ts2,     0x2F0
        .equ    Tval,    0x2F8
        .equ    Tval2,   0x300
        .equ    TselS,   0x308
        .equ    TSprod,  0x310
        .equ    Tscrap,  0x318
        .equ    Thybrid, 0x320
        .equ    Ttiny,   0x328
        .equ    Tsdens,  0x330
        .equ    Tspres,  0x338
        .equ    Tcvisc,  0x340

/* ------------------------------------------------------------------ */
        .text

/* ----- flattening step for one neighbour ------------------------- */
        .macro  FLATSTEP jk
        movsd   xmm0, [r10 + \jk + 88]          /* p[j+1] */
        subsd   xmm0, [r10 + \jk - 24]          /* p[j+1]-p[j-1] */
        andpd   xmm0, [rip + .Labsmask]
        movsd   xmm1, [r10 + \jk + 144]         /* p[j+2] */
        subsd   xmm1, [r10 + \jk - 80]
        andpd   xmm1, [rip + .Labsmask]
        maxsd   xmm1, [rip + .Lc1e99]           /* denom >= 1e-99 */
        movsd   xmm2, xmm0
        divsd   xmm2, xmm1                       /* beta */
        movsd   xmm3, [r10 + \jk + 40]           /* gamma[j] */
        mulsd   xmm3, [r10 + \jk + 32]           /* * p[j] */
        divsd   xmm0, xmm3                       /* z */
        movsd   xmm4, [r10 + \jk + 64]           /* u[j+1] */
        movsd   xmm5, [r10 + \jk - 48]           /* u[j-1] */
        comisd  xmm4, xmm5
        jae     1f
        movsd   xmm4, [rip + .Lc085]
        movsd   xmm5, [rip + .Lc085]
        subsd   xmm5, [rip + .Lc075]             /* 0.85-0.75 */
        subsd   xmm4, xmm2                        /* 0.85-beta */
        divsd   xmm4, xmm5
        maxsd   xmm4, [rip + .Lc0]
        minsd   xmm4, [rip + .Lc1]                /* clamp 0..1 */
        movsd   xmm5, [rip + .Lc075]
        subsd   xmm5, xmm0                        /* 0.75-z */
        divsd   xmm5, [rip + .Lc05]
        minsd   xmm5, [rip + .Lc1]                /* cap at 1 */
        maxsd   xmm5, xmm4                        /* max */
        jmp     2f
1:
        movsd   xmm5, [rip + .Lc1]
2:
        minsd   xmm5, [rbp - Tcoef]               /* coef = min(coef, v) */
        movsd   [rbp - Tcoef], xmm5
        .endm

/* ----- zero flux test ------------------------------------------- */
        .macro  CHKZERO addr
        movsd   xmm7, \addr
        comisd  xmm7, [rip + .Lc0]
        jbe     3f
        comisd  xmm7, [rbp - Ttiny]
        jb      .Lzeroflux
3:
        .endm

/* ----- conserved vector + physical flux for one side ------------ */
        .macro  CONSERVED st, UU, FF
        movsd   xmm2, [rbp - \st + 8]            /* u */
        movsd   xmm3, [rbp - \st + 16]           /* v */
        movsd   xmm4, [rbp - \st + 24]           /* w */
        movsd   xmm5, xmm2
        mulsd   xmm5, xmm2
        movsd   xmm6, xmm3
        mulsd   xmm6, xmm3
        addsd   xmm5, xmm6
        movsd   xmm6, xmm4
        mulsd   xmm6, xmm4
        addsd   xmm5, xmm6                        /* u2+v2+w2 */
        movsd   xmm7, [rbp - \st + 0]            /* rho */
        mulsd   xmm7, xmm5
        mulsd   xmm7, [rip + .Lc05]
        addsd   xmm7, [rbp - \st + 48]           /* E */
        movsd   [rbp - \UU + 32], xmm7
        movsd   xmm0, [rbp - \st + 0]
        movsd   [rbp - \UU + 0], xmm0
        mulsd   xmm0, xmm2                        /* rho u */
        movsd   [rbp - \UU + 8], xmm0
        movsd   xmm1, [rbp - \st + 0]
        mulsd   xmm1, xmm3
        movsd   [rbp - \UU + 16], xmm1
        movsd   xmm1, [rbp - \st + 0]
        mulsd   xmm1, xmm4
        movsd   [rbp - \UU + 24], xmm1
        movsd   [rbp - \FF + 0], xmm0
        movsd   xmm1, xmm0
        mulsd   xmm1, xmm2
        addsd   xmm1, [rbp - \st + 32]           /* rho u u + p */
        movsd   [rbp - \FF + 8], xmm1
        movsd   xmm1, xmm0
        mulsd   xmm1, xmm3
        movsd   [rbp - \FF + 16], xmm1
        movsd   xmm1, xmm0
        mulsd   xmm1, xmm4
        movsd   [rbp - \FF + 24], xmm1
        movsd   xmm1, xmm7
        addsd   xmm1, [rbp - \st + 32]           /* (E+p) */
        mulsd   xmm1, xmm2
        movsd   [rbp - \FF + 32], xmm1
        .endm

/* ------------------------------------------------------------------ */

        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        push    rbp
        mov     rbp, rsp
        push    rbx
        push    r12
        push    r13
        push    r14
        push    r15
        sub     rsp, 0x358

/* rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux
   xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc             */
        lea     r12, [rsi + 224]                /* cell 0 of q */
        lea     r13, [rdx + 8]                  /* cell 0 of shock */
        mov     r14, r8
        mov     r15, rdi
        mov     [rbp - Thybrid], rcx
        movsd   [rbp - Ttiny], xmm0
        movsd   [rbp - Tsdens], xmm1
        movsd   [rbp - Tspres], xmm2
        movsd   [rbp - Tcvisc], xmm3

        mov     rbx, -1                         /* cell c */
        lea     r10, [r12 - 56]                 /* address of cell c */
.Lcellloop:

/* ================= 1. flattening ================= */
        movsd   xmm0, [rip + .Lc1]
        movsd   [rbp - Tcoef], xmm0

        FLATSTEP -56
        FLATSTEP 0
        FLATSTEP 56

        movsd   xmm0, [rip + .Lc1]
        subsd   xmm0, [rbp - Tcoef]
        movsd   [rbp - Tone], xmm0              /* 1 - coef */

/* ================= 2. WENO reconstruction ================= */
        xor     edx, edx                        /* 8 * v */
        mov     r11d, 7
.Lwloop:
        movsd   xmm8,  [r10 + rdx - 112]        /* s0 */
        movsd   xmm9,  [r10 + rdx - 56]         /* s1 */
        movsd   xmm10, [r10 + rdx]              /* s2 */
        movsd   xmm11, [r10 + rdx + 56]         /* s3 */
        movsd   xmm12, [r10 + rdx + 112]        /* s4 */
        movsd   [rbp - Ts2], xmm10

        /* b1 */
        movsd   xmm0, xmm9
        addsd   xmm0, xmm0
        movsd   xmm1, xmm8
        subsd   xmm1, xmm0
        addsd   xmm1, xmm10
        mulsd   xmm1, xmm1
        movsd   xmm2, xmm9
        mulsd   xmm2, [rip + .Lc4]
        movsd   xmm3, xmm8
        subsd   xmm3, xmm2
        movsd   xmm2, xmm10
        mulsd   xmm2, [rip + .Lc3]
        addsd   xmm3, xmm2
        mulsd   xmm3, xmm3
        mulsd   xmm1, [rip + .Lck1312]
        mulsd   xmm3, [rip + .Lc025]
        addsd   xmm1, xmm3
        movsd   [rbp - Tb1], xmm1

        /* b2 */
        movsd   xmm0, xmm10
        addsd   xmm0, xmm0
        movsd   xmm1, xmm9
        subsd   xmm1, xmm0
        addsd   xmm1, xmm11
        mulsd   xmm1, xmm1
        movsd   xmm3, xmm9
        subsd   xmm3, xmm11
        mulsd   xmm3, xmm3
        mulsd   xmm1, [rip + .Lck1312]
        mulsd   xmm3, [rip + .Lc025]
        addsd   xmm1, xmm3
        movsd   [rbp - Tb2], xmm1

        /* b3 */
        movsd   xmm0, xmm11
        addsd   xmm0, xmm0
        movsd   xmm1, xmm10
        subsd   xmm1, xmm0
        addsd   xmm1, xmm12
        mulsd   xmm1, xmm1
        movsd   xmm2, xmm10
        mulsd   xmm2, [rip + .Lc3]
        movsd   xmm3, xmm11
        mulsd   xmm3, [rip + .Lc4]
        subsd   xmm2, xmm3
        addsd   xmm2, xmm12
        mulsd   xmm2, xmm2
        mulsd   xmm1, [rip + .Lck1312]
        mulsd   xmm2, [rip + .Lc025]
        addsd   xmm1, xmm2
        movsd   [rbp - Tb3], xmm1

        /* tau, c1, c2, c3 */
        movsd   xmm13, [rbp - Tb1]
        subsd   xmm13, [rbp - Tb3]
        andpd   xmm13, [rip + .Labsmask]        /* tau */
        movsd   xmm1, [rbp - Tb1]
        addsd   xmm1, [rip + .Lc1e36]
        movsd   xmm2, xmm13
        divsd   xmm2, xmm1
        addsd   xmm2, [rip + .Lc1]
        movsd   [rbp - Tc1], xmm2
        movsd   xmm1, [rbp - Tb2]
        addsd   xmm1, [rip + .Lc1e36]
        movsd   xmm2, xmm13
        divsd   xmm2, xmm1
        addsd   xmm2, [rip + .Lc1]
        movsd   [rbp - Tc2], xmm2
        movsd   xmm1, [rbp - Tb3]
        addsd   xmm1, [rip + .Lc1e36]
        movsd   xmm2, xmm13
        divsd   xmm2, xmm1
        addsd   xmm2, [rip + .Lc1]
        movsd   [rbp - Tc3], xmm2

        /* right face value */
        movsd   xmm0, xmm8
        addsd   xmm0, xmm0
        movsd   xmm1, xmm9
        mulsd   xmm1, [rip + .Lc7]
        subsd   xmm0, xmm1
        movsd   xmm1, xmm10
        mulsd   xmm1, [rip + .Lc11]
        addsd   xmm0, xmm1
        divsd   xmm0, [rip + .Lc6]
        movsd   xmm5, xmm0                       /* p1 */
        movsd   xmm0, xmm10
        mulsd   xmm0, [rip + .Lc5]
        subsd   xmm0, xmm9
        movsd   xmm1, xmm11
        addsd   xmm1, xmm11
        addsd   xmm0, xmm1
        divsd   xmm0, [rip + .Lc6]
        movsd   xmm6, xmm0                       /* p2 */
        movsd   xmm0, xmm10
        addsd   xmm0, xmm10
        movsd   xmm1, xmm11
        mulsd   xmm1, [rip + .Lc5]
        addsd   xmm0, xmm1
        subsd   xmm0, xmm12
        divsd   xmm0, [rip + .Lc6]
        movsd   xmm7, xmm0                       /* p3 */
        movsd   xmm0, [rbp - Tc1]
        mulsd   xmm0, [rip + .Lc01]
        movsd   xmm1, [rbp - Tc2]
        mulsd   xmm1, [rip + .Lc06]
        movsd   xmm2, [rbp - Tc3]
        mulsd   xmm2, [rip + .Lc03]
        mulsd   xmm5, xmm0
        mulsd   xmm6, xmm1
        mulsd   xmm7, xmm2
        movsd   xmm3, xmm5
        addsd   xmm3, xmm6
        addsd   xmm3, xmm7
        addsd   xmm0, xmm1
        addsd   xmm0, xmm2
        divsd   xmm3, xmm0
        movsd   [rbp - Tval], xmm3

        /* left face value */
        movsd   xmm0, xmm9
        mulsd   xmm0, [rip + .Lc5]
        subsd   xmm0, xmm8
        movsd   xmm1, xmm10
        addsd   xmm1, xmm10
        addsd   xmm0, xmm1
        divsd   xmm0, [rip + .Lc6]
        movsd   xmm5, xmm0                       /* q1 */
        movsd   xmm0, xmm9
        addsd   xmm0, xmm9
        movsd   xmm1, xmm10
        mulsd   xmm1, [rip + .Lc5]
        addsd   xmm0, xmm1
        subsd   xmm0, xmm11
        divsd   xmm0, [rip + .Lc6]
        movsd   xmm6, xmm0                       /* q2 */
        movsd   xmm0, xmm10
        mulsd   xmm0, [rip + .Lc11]
        movsd   xmm1, xmm11
        mulsd   xmm1, [rip + .Lc7]
        subsd   xmm0, xmm1
        movsd   xmm1, xmm12
        addsd   xmm1, xmm12
        addsd   xmm0, xmm1
        divsd   xmm0, [rip + .Lc6]
        movsd   xmm7, xmm0                       /* q3 */
        movsd   xmm0, [rbp - Tc1]
        mulsd   xmm0, [rip + .Lc03]
        movsd   xmm1, [rbp - Tc2]
        mulsd   xmm1, [rip + .Lc06]
        movsd   xmm2, [rbp - Tc3]
        mulsd   xmm2, [rip + .Lc01]
        mulsd   xmm5, xmm0
        mulsd   xmm6, xmm1
        mulsd   xmm7, xmm2
        movsd   xmm3, xmm5
        addsd   xmm3, xmm6
        addsd   xmm3, xmm7
        addsd   xmm0, xmm1
        addsd   xmm0, xmm2
        divsd   xmm3, xmm0
        movsd   [rbp - Tval2], xmm3

        /* flatten blending and monotonicity test */
        movsd   xmm0, [rbp - Tcoef]
        mulsd   xmm0, [rbp - Tval]
        movsd   xmm1, [rbp - Tone]
        mulsd   xmm1, xmm10
        addsd   xmm0, xmm1                        /* right* */
        movsd   xmm2, [rbp - Tcoef]
        mulsd   xmm2, [rbp - Tval2]
        movsd   xmm3, [rbp - Tone]
        mulsd   xmm3, xmm10
        addsd   xmm2, xmm3                        /* left* */
        movsd   xmm4, xmm0
        subsd   xmm4, xmm10
        movsd   xmm5, xmm10
        subsd   xmm5, xmm2
        mulsd   xmm4, xmm5
        comisd  xmm4, [rip + .Lc0]
        jbe     .Lweno_s2
        movsd   [rbp + rdx - 0x80], xmm2         /* CURL[v] */
        movsd   [rbp + rdx - 0xC0], xmm0         /* CURR[v] */
        jmp     .Lweno_next
.Lweno_s2:
        movsd   [rbp + rdx - 0x80], xmm10
        movsd   [rbp + rdx - 0xC0], xmm10
.Lweno_next:
        add     rdx, 8
        dec     r11
        jnz     .Lwloop

        /* density / pressure floors */
        movsd   xmm0, [rbp - CURL]
        maxsd   xmm0, [rbp - Tsdens]
        movsd   [rbp - CURL], xmm0
        movsd   xmm0, [rbp - CURR]
        maxsd   xmm0, [rbp - Tsdens]
        movsd   [rbp - CURR], xmm0
        movsd   xmm0, [rbp - CURL + 32]
        maxsd   xmm0, [rbp - Tspres]
        movsd   [rbp - CURL + 32], xmm0
        movsd   xmm0, [rbp - CURR + 32]
        maxsd   xmm0, [rbp - Tspres]
        movsd   [rbp - CURR + 32], xmm0

/* ================= 3. Riemann solver (face c) ================= */
        test    rbx, rbx
        js      .Lafterflux

        CHKZERO [rbp - PREVR]                    /* rho L */
        CHKZERO [rbp - PREVR + 32]               /* p  L */
        CHKZERO [rbp - CURL]                     /* rho R */
        CHKZERO [rbp - CURL + 32]                /* p  R */
        jmp     .Lsolve

.Lzeroflux:
        xorpd   xmm0, xmm0
        movsd   [rbp - FS +  0], xmm0
        movsd   [rbp - FS +  8], xmm0
        movsd   [rbp - FS + 16], xmm0
        movsd   [rbp - FS + 24], xmm0
        movsd   [rbp - FS + 32], xmm0
        jmp     .Lvisc

.Lsolve:
        /* sound speeds */
        movsd   xmm0, [rbp - PREVR + 40]
        mulsd   xmm0, [rbp - PREVR + 32]
        divsd   xmm0, [rbp - PREVR + 0]
        sqrtsd  xmm0, xmm0
        movsd   [rbp - TCsL], xmm0
        movsd   xmm0, [rbp - CURL + 40]
        mulsd   xmm0, [rbp - CURL + 32]
        divsd   xmm0, [rbp - CURL + 0]
        sqrtsd  xmm0, xmm0
        movsd   [rbp - TCsR], xmm0

        CONSERVED  PREVR, UL, FL
        CONSERVED  CURL,  UR, FR

        /* wave speed estimates */
        movsd   xmm0, [rbp - PREVR + 8]
        subsd   xmm0, [rbp - TCsL]
        movsd   xmm1, [rbp - CURL + 8]
        subsd   xmm1, [rbp - TCsR]
        minsd   xmm0, xmm1
        movsd   [rbp - TSL], xmm0
        movsd   xmm0, [rbp - PREVR + 8]
        addsd   xmm0, [rbp - TCsL]
        movsd   xmm1, [rbp - CURL + 8]
        addsd   xmm1, [rbp - TCsR]
        maxsd   xmm0, xmm1
        movsd   [rbp - TSR], xmm0

        /* --- hybrid / non-hybrid selection --- */
        mov     rax, [rbp - Thybrid]
        test    rax, rax
        jz      .Lnonhyb
        mov     rdx, [r13 + 8*rbx - 8]           /* shock flag of cell f-1 */
        or      rdx, [r13 + 8*rbx]               /* shock flag of cell f   */
        jz      .Lnonhyb
        movsd   xmm0, [rbp - TSL]
        comisd  xmm0, [rip + .Lc0]
        ja      .LfluxFL
        movsd   xmm0, [rbp - TSR]
        comisd  xmm0, [rip + .Lc0]
        jb      .LfluxFR
        jmp     .Lhll

.Lnonhyb:
        movsd   xmm0, [rbp - TSL]
        comisd  xmm0, [rip + .Lc0]
        jae     .LfluxFL
        /* contact quantities */
        movsd   xmm0, [rbp - TSR]
        subsd   xmm0, [rbp - CURL + 8]           /* SR-uR */
        movsd   xmm1, [rbp - CURL + 0]
        mulsd   xmm1, xmm0                       /* rhoR(SR-uR) */
        movsd   xmm2, [rbp - TSL]
        subsd   xmm2, [rbp - PREVR + 8]          /* SL-uL */
        movsd   xmm3, [rbp - PREVR + 0]
        mulsd   xmm3, xmm2                       /* rhoL(SL-uL) */
        movsd   xmm4, xmm1
        subsd   xmm4, xmm3                       /* denominator */
        movsd   xmm5, xmm1
        mulsd   xmm5, [rbp - CURL + 8]
        movsd   xmm6, xmm3
        mulsd   xmm6, [rbp - PREVR + 8]
        subsd   xmm5, xmm6
        addsd   xmm5, [rbp - PREVR + 32]
        subsd   xmm5, [rbp - CURL + 32]
        divsd   xmm5, xmm4                       /* qs */
        movsd   [rbp - Tqs], xmm5
        movsd   xmm6, xmm5
        subsd   xmm6, [rbp - PREVR + 8]
        mulsd   xmm6, xmm3                        /* rhoL(SL-uL)(qs-uL) */
        addsd   xmm6, [rbp - PREVR + 32]          /* + pL */
        movsd   [rbp - Tps], xmm6

        comisd  xmm5, [rip + .Lc0]
        jae     .LstarL
        movsd   xmm0, [rbp - TSR]
        comisd  xmm0, [rip + .Lc0]
        jae     .LstarR
        jmp     .LfluxFR

.LstarL:
        xor     rax, rax
        movsd   xmm0, [rbp - TSL]
        jmp     .Lstar
.LstarR:
        mov     rax, 0x40
        movsd   xmm0, [rbp - TSR]
.Lstar:
        movsd   [rbp - TselS], xmm0              /* S */
        lea     r8, [rbp + rax - 0x100]           /* U of chosen side */
        lea     r9, [rbp + rax - 0x180]           /* F of chosen side */
        movsd   xmm1, xmm0
        subsd   xmm1, [rbp + rax - 0x38]          /* S-u */
        movsd   xmm2, xmm0
        subsd   xmm2, [rbp - Tqs]                /* S-qs */
        movsd   xmm3, xmm1
        divsd   xmm3, xmm2                        /* r */
        movsd   xmm4, [rbp + rax - 0x40]          /* rho */
        movsd   xmm5, xmm4
        mulsd   xmm5, xmm3                        /* rho r */
        movsd   [rbp - US + 0], xmm5
        mulsd   xmm5, [rbp - Tqs]                /* rho r qs */
        movsd   [rbp - US + 8], xmm5
        movsd   xmm5, xmm4
        mulsd   xmm5, [rbp + rax - 0x30]          /* rho v */
        mulsd   xmm5, xmm3
        movsd   [rbp - US + 16], xmm5
        movsd   xmm5, xmm4
        mulsd   xmm5, [rbp + rax - 0x28]          /* rho w */
        mulsd   xmm5, xmm3
        movsd   [rbp - US + 24], xmm5
        movsd   xmm5, [rbp + rax - 0xE0]          /* E */
        mulsd   xmm5, xmm3                        /* E r */
        movsd   xmm6, [rbp - Tps]
        mulsd   xmm6, [rbp - Tqs]
        movsd   xmm7, [rbp + rax - 0x20]          /* p */
        mulsd   xmm7, [rbp + rax - 0x38]          /* p u */
        subsd   xmm6, xmm7
        divsd   xmm6, xmm2
        addsd   xmm5, xmm6
        movsd   [rbp - US + 32], xmm5

        mov     ecx, 5
        xor     edx, edx
.Lstarloop:
        movsd   xmm3, [rbp + rdx - 0x200]
        subsd   xmm3, [r8 + rdx]
        mulsd   xmm3, [rbp - TselS]
        addsd   xmm3, [r9 + rdx]
        movsd   [rbp + rdx - 0x240], xmm3
        add     rdx, 8
        dec     ecx
        jnz     .Lstarloop
        jmp     .Lvisc

.Lhll:
        movsd   xmm2, [rbp - TSR]
        subsd   xmm2, [rbp - TSL]                /* SR-SL */
        movsd   xmm0, [rbp - TSR]
        mulsd   xmm0, [rbp - TSL]                /* SR*SL */
        movsd   [rbp - TSprod], xmm0
        mov     ecx, 5
        xor     edx, edx
.Lhllloop:
        movsd   xmm3, [rbp + rdx - 0x180]
        mulsd   xmm3, [rbp - TSR]
        movsd   xmm4, [rbp + rdx - 0x1C0]
        mulsd   xmm4, [rbp - TSL]
        subsd   xmm3, xmm4
        movsd   xmm4, [rbp + rdx - 0x140]
        subsd   xmm4, [rbp + rdx - 0x100]
        mulsd   xmm4, [rbp - TSprod]
        addsd   xmm3, xmm4
        divsd   xmm3, xmm2
        movsd   [rbp + rdx - 0x240], xmm3
        add     rdx, 8
        dec     ecx
        jnz     .Lhllloop
        jmp     .Lvisc

.LfluxFL:
        movsd   xmm0, [rbp - FL +  0]
        movsd   [rbp - FS +  0], xmm0
        movsd   xmm0, [rbp - FL +  8]
        movsd   [rbp - FS +  8], xmm0
        movsd   xmm0, [rbp - FL + 16]
        movsd   [rbp - FS + 16], xmm0
        movsd   xmm0, [rbp - FL + 24]
        movsd   [rbp - FS + 24], xmm0
        movsd   xmm0, [rbp - FL + 32]
        movsd   [rbp - FS + 32], xmm0
        jmp     .Lvisc

.LfluxFR:
        movsd   xmm0, [rbp - FR +  0]
        movsd   [rbp - FS +  0], xmm0
        movsd   xmm0, [rbp - FR +  8]
        movsd   [rbp - FS +  8], xmm0
        movsd   xmm0, [rbp - FR + 16]
        movsd   [rbp - FS + 16], xmm0
        movsd   xmm0, [rbp - FR + 24]
        movsd   [rbp - FS + 24], xmm0
        movsd   xmm0, [rbp - FR + 32]
        movsd   [rbp - FS + 32], xmm0

/* ================= 4. viscosity ================= */
.Lvisc:
        movsd   xmm0, [r10 - 48]                  /* u of cell f-1 */
        subsd   xmm0, [r10 + 8]                   /* u of cell f */
        maxsd   xmm0, [rip + .Lc0]
        mulsd   xmm0, [rbp - Tcvisc]              /* nu */

        /* mass */
        movsd   xmm1, [r10 - 56]
        subsd   xmm1, [r10]
        mulsd   xmm1, xmm0
        addsd   xmm1, [rbp - FS + 0]
        movsd   [rbp - FS + 0], xmm1
        /* x-momentum */
        movsd   xmm1, [r10 - 56]
        mulsd   xmm1, [r10 - 48]
        movsd   xmm2, [r10]
        mulsd   xmm2, [r10 + 8]
        subsd   xmm1, xmm2
        mulsd   xmm1, xmm0
        addsd   xmm1, [rbp - FS + 8]
        movsd   [rbp - FS + 8], xmm1
        /* y-momentum */
        movsd   xmm1, [r10 - 56]
        mulsd   xmm1, [r10 - 40]
        movsd   xmm2, [r10]
        mulsd   xmm2, [r10 + 16]
        subsd   xmm1, xmm2
        mulsd   xmm1, xmm0
        addsd   xmm1, [rbp - FS + 16]
        movsd   [rbp - FS + 16], xmm1
        /* z-momentum */
        movsd   xmm1, [r10 - 56]
        mulsd   xmm1, [r10 - 32]
        movsd   xmm2, [r10]
        mulsd   xmm2, [r10 + 24]
        subsd   xmm1, xmm2
        mulsd   xmm1, xmm0
        addsd   xmm1, [rbp - FS + 24]
        movsd   [rbp - FS + 24], xmm1
        /* energy */
        movsd   xmm1, [r10 - 48]
        mulsd   xmm1, xmm1
        movsd   xmm2, [r10 - 40]
        mulsd   xmm2, xmm2
        addsd   xmm1, xmm2
        movsd   xmm2, [r10 - 32]
        mulsd   xmm2, xmm2
        addsd   xmm1, xmm2
        movsd   xmm2, [r10 - 56]
        mulsd   xmm2, xmm1
        mulsd   xmm2, [rip + .Lc05]
        addsd   xmm2, [r10 - 8]                   /* + eint(A) */
        movsd   xmm3, [r10 + 8]
        mulsd   xmm3, xmm3
        movsd   xmm4, [r10 + 16]
        mulsd   xmm4, xmm4
        addsd   xmm3, xmm4
        movsd   xmm4, [r10 + 24]
        mulsd   xmm4, xmm4
        addsd   xmm3, xmm4
        movsd   xmm4, [r10]
        mulsd   xmm4, xmm3
        mulsd   xmm4, [rip + .Lc05]
        addsd   xmm4, [r10 + 48]                  /* + eint(B) */
        subsd   xmm2, xmm4
        mulsd   xmm2, xmm0
        addsd   xmm2, [rbp - FS + 32]
        movsd   [rbp - FS + 32], xmm2

        /* store flux of face c */
        imul    rax, rbx, 40
        lea     rdx, [r14 + rax]
        movsd   xmm0, [rbp - FS +  0]
        movsd   [rdx +  0], xmm0
        movsd   xmm0, [rbp - FS +  8]
        movsd   [rdx +  8], xmm0
        movsd   xmm0, [rbp - FS + 16]
        movsd   [rdx + 16], xmm0
        movsd   xmm0, [rbp - FS + 24]
        movsd   [rdx + 24], xmm0
        movsd   xmm0, [rbp - FS + 32]
        movsd   [rdx + 32], xmm0

/* ---------------- next cell ---------------- */
.Lafterflux:
        mov     rax, [rbp - CURR + 0]
        mov     [rbp - PREVR + 0], rax
        mov     rax, [rbp - CURR + 8]
        mov     [rbp - PREVR + 8], rax
        mov     rax, [rbp - CURR + 16]
        mov     [rbp - PREVR + 16], rax
        mov     rax, [rbp - CURR + 24]
        mov     [rbp - PREVR + 24], rax
        mov     rax, [rbp - CURR + 32]
        mov     [rbp - PREVR + 32], rax
        mov     rax, [rbp - CURR + 40]
        mov     [rbp - PREVR + 40], rax
        mov     rax, [rbp - CURR + 48]
        mov     [rbp - PREVR + 48], rax

        add     rbx, 1
        add     r10, 56
        cmp     rbx, r15
        jle     .Lcellloop

        add     rsp, 0x358
        pop     r15
        pop     r14
        pop     r13
        pop     r12
        pop     rbx
        pop     rbp
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .p2align 4
.Labsmask:  .quad   0x7fffffffffffffff, 0x7fffffffffffffff
        .p2align 3
.Lc0:       .double 0.0
.Lc1:       .double 1.0
.Lc05:      .double 0.5
.Lc025:     .double 0.25
.Lc3:       .double 3.0
.Lc4:       .double 4.0
.Lc5:       .double 5.0
.Lc6:       .double 6.0
.Lc7:       .double 7.0
.Lc11:      .double 11.0
.Lc01:      .double 0.1
.Lc03:      .double 0.3
.Lc06:      .double 0.6
.Lc085:     .double 0.85
.Lc075:     .double 0.75
.Lck1312:   .quad   0x3ff1555555555555   /* 13/12 */
.Lc1e36:    .double 1e-36
.Lc1e99:    .double 1e-99
