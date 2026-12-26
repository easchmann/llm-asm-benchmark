/* spark_faceflux: WENO5-style reconstruction + flattening + HLLC/HLL hybrid
 * Riemann flux + artificial viscosity.  x86-64 SysV, GNU as, AT&T syntax.
 * Scalar SSE2 only, no calls, fixed stack frame (independent of n).
 *
 * Arguments:
 *   rdi = n, rsi = q, rdx = shock, rcx = hybrid,
 *   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc,
 *   r8 = flux
 */

    .text

/* ---------- stack frame layout (byte offsets from rsp) ---------- */
    .equ STL,    0        /* left state of current face  (right of cell f-1), 7 doubles */
    .equ STR,    56       /* right state of face f (left of cell f), 7 doubles          */
    .equ RN,     112      /* right reconstruction of cell c, 7 doubles                  */
    .equ UAL,    168      /* U vector of L state, 5 doubles                             */
    .equ UAR,    208      /* U vector of R state, 5 doubles                             */
    .equ FAL,    248      /* F vector of L state, 5 doubles                             */
    .equ FAR,    288      /* F vector of R state, 5 doubles                             */
    .equ FX,     328      /* Riemann flux F, 5 doubles                                  */
    .equ USTAR,  368      /* U* vector, 5 doubles                                       */
    .equ CAS,    408      /* viscosity vector C_A, 5 doubles                            */
    .equ CBS,    448      /* viscosity vector C_B, 5 doubles                            */
    .equ CSL,    488
    .equ CSR,    496
    .equ SLV,    504
    .equ SRV,    512
    .equ QSV,    520
    .equ PSV,    528
    .equ SSV,    536
    .equ DDV,    544
    .equ NUV,    552
    .equ CK1,    560
    .equ CK2,    568
    .equ CK3,    576
    .equ B1S,    584
    .equ B2S,    592
    .equ B3S,    600
    .equ TAUS,   608
    .equ WR1,    616
    .equ WR2,    624
    .equ WR3,    632
    .equ WL1,    640
    .equ WL2,    648
    .equ WL3,    656
    .equ RRS,    664
    .equ LLS,    672
    .equ FLATV,  680
    .equ DEN1S,  688
    .equ TINYS,  696
    .equ SDENS,  704
    .equ SPRS,   712
    .equ CVIS,   720
    .equ HYBS,   728
    .equ SRSLS,  736
    .equ FRAME,  752

/* ---------- macros ---------- */

/* Compute sound speed, U-vector and F-vector of a primitive state at frame offset B.
 * Outputs: CSO (sound speed), UO[0..4], FO[0..4] at frame offsets. */
    .macro DERIVE B, CSO, UO, FO
        movsd \B+40(%rsp), %xmm0          /* gamma */
        mulsd \B+32(%rsp), %xmm0          /* gamma*p */
        divsd \B(%rsp), %xmm0             /* /rho */
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, \CSO(%rsp)
        movsd \B(%rsp), %xmm4             /* rho */
        movsd \B+8(%rsp), %xmm1           /* u */
        movsd \B+16(%rsp), %xmm2          /* v */
        movsd \B+24(%rsp), %xmm3          /* w */
        movapd %xmm1, %xmm5
        mulsd %xmm1, %xmm5                /* u^2 */
        movapd %xmm2, %xmm6
        mulsd %xmm2, %xmm6
        addsd %xmm6, %xmm5
        movapd %xmm3, %xmm6
        mulsd %xmm3, %xmm6
        addsd %xmm6, %xmm5                /* u^2+v^2+w^2 */
        movapd %xmm4, %xmm6
        mulsd C05(%rip), %xmm6            /* 0.5*rho */
        mulsd %xmm5, %xmm6                /* 0.5*rho*sum */
        addsd \B+48(%rsp), %xmm6          /* + re  => E */
        movsd %xmm6, \UO+32(%rsp)
        movsd %xmm4, \UO(%rsp)            /* U0 = rho */
        movapd %xmm4, %xmm7
        mulsd %xmm1, %xmm7                /* rho*u */
        movsd %xmm7, \UO+8(%rsp)          /* U1 */
        movapd %xmm4, %xmm8
        mulsd %xmm2, %xmm8
        movsd %xmm8, \UO+16(%rsp)         /* U2 = rho*v */
        movapd %xmm4, %xmm8
        mulsd %xmm3, %xmm8
        movsd %xmm8, \UO+24(%rsp)         /* U3 = rho*w */
        movsd %xmm7, \FO(%rsp)            /* F0 = rho*u */
        movapd %xmm7, %xmm8
        mulsd %xmm1, %xmm8
        addsd \B+32(%rsp), %xmm8
        movsd %xmm8, \FO+8(%rsp)          /* F1 = rho*u*u + p */
        movapd %xmm7, %xmm8
        mulsd %xmm2, %xmm8
        movsd %xmm8, \FO+16(%rsp)         /* F2 = rho*u*v */
        movapd %xmm7, %xmm8
        mulsd %xmm3, %xmm8
        movsd %xmm8, \FO+24(%rsp)         /* F3 = rho*u*w */
        movapd %xmm6, %xmm8
        addsd \B+32(%rsp), %xmm8          /* E + p */
        mulsd %xmm1, %xmm8
        movsd %xmm8, \FO+32(%rsp)         /* F4 = (E+p)*u */
    .endm

/* Viscosity C vector of raw cell at register \base: (rho, rho u, rho v, rho w, rho*0.5*sum + re) */
    .macro CVEC base, dst
        movsd 0(\base), %xmm0
        movsd 8(\base), %xmm1
        movsd 16(\base), %xmm2
        movsd 24(\base), %xmm3
        movsd %xmm0, \dst(%rsp)
        movapd %xmm0, %xmm4
        mulsd %xmm1, %xmm4
        movsd %xmm4, \dst+8(%rsp)
        movapd %xmm0, %xmm4
        mulsd %xmm2, %xmm4
        movsd %xmm4, \dst+16(%rsp)
        movapd %xmm0, %xmm4
        mulsd %xmm3, %xmm4
        movsd %xmm4, \dst+24(%rsp)
        movapd %xmm1, %xmm5
        mulsd %xmm1, %xmm5
        movapd %xmm2, %xmm6
        mulsd %xmm2, %xmm6
        addsd %xmm6, %xmm5
        movapd %xmm3, %xmm6
        mulsd %xmm3, %xmm6
        addsd %xmm6, %xmm5
        movapd %xmm0, %xmm4
        mulsd C05(%rip), %xmm4
        mulsd %xmm5, %xmm4
        addsd 48(\base), %xmm4
        movsd %xmm4, \dst+32(%rsp)
    .endm

    .globl spark_faceflux
    .type spark_faceflux, @function
spark_faceflux:
    pushq %rbx
    pushq %rbp
    pushq %r13
    pushq %r14
    pushq %r15
    subq $FRAME, %rsp

    movq %rdi, %r13                 /* n */
    movq %rsi, %r15                 /* q */
    movq %rdx, %r14                 /* shock */
    movq %r8, %rbx                  /* flux */
    movq %rcx, HYBS(%rsp)
    movsd %xmm0, TINYS(%rsp)
    movsd %xmm1, SDENS(%rsp)
    movsd %xmm2, SPRS(%rsp)
    movsd %xmm3, CVIS(%rsp)
    movsd C085(%rip), %xmm0
    subsd C075(%rip), %xmm0         /* 0.85-0.75 */
    movsd %xmm0, DEN1S(%rsp)

    movq $-1, %rbp                  /* c = -1 .. n */

.Lcloop:
    /* r11 = pointer to cell c in q */
    imulq $56, %rbp, %r11
    addq %r15, %r11
    addq $224, %r11

    /* ---------- step 1: flattening coefficient ---------- */
    movsd ONE(%rip), %xmm15         /* m = 1 */
    leaq -56(%r11), %r10            /* cell j = c-1 */
    movl $3, %r9d
.Lflat:
    movsd 88(%r10), %xmm0           /* p[j+1] */
    subsd -24(%r10), %xmm0          /* - p[j-1] */
    andpd ABSM(%rip), %xmm0         /* d1 */
    movsd 144(%r10), %xmm1          /* p[j+2] */
    subsd -80(%r10), %xmm1          /* - p[j-2] */
    andpd ABSM(%rip), %xmm1         /* d2 */
    maxsd C1E99(%rip), %xmm1        /* max(d2,1e-99) */
    movapd %xmm0, %xmm2
    divsd %xmm1, %xmm2              /* beta */
    movsd 40(%r10), %xmm3          /* gamma[j] */
    mulsd 32(%r10), %xmm3          /* * p[j] */
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4              /* z */
    movsd C085(%rip), %xmm5
    subsd %xmm2, %xmm5              /* 0.85 - beta */
    divsd DEN1S(%rsp), %xmm5
    minsd ONE(%rip), %xmm5
    maxsd ZEROD(%rip), %xmm5        /* g */
    movsd 64(%r10), %xmm6          /* u[j+1] */
    ucomisd -48(%r10), %xmm6        /* compare with u[j-1] */
    jae 31f
    movsd C075(%rip), %xmm7
    subsd %xmm4, %xmm7              /* 0.75 - z */
    divsd C05(%rip), %xmm7          /* / (0.75-0.25) */
    minsd ONE(%rip), %xmm7
    maxsd %xmm7, %xmm5              /* g = max(g, .) */
    jmp 41f
31:
    movsd ONE(%rip), %xmm5          /* g = 1 */
41:
    minsd %xmm5, %xmm15             /* m = min(m, g) */
    addq $56, %r10
    decl %r9d
    jnz .Lflat
    movsd %xmm15, FLATV(%rsp)

    /* ---------- step 2: WENO reconstruction for all 7 variables ---------- */
    xorl %r8d, %r8d
.Lkloop:
    movsd -112(%r11,%r8,1), %xmm0   /* s0 */
    movsd -56(%r11,%r8,1), %xmm1    /* s1 */
    movsd (%r11,%r8,1), %xmm2       /* s2 */
    movsd 56(%r11,%r8,1), %xmm3     /* s3 */
    movsd 112(%r11,%r8,1), %xmm4    /* s4 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movapd %xmm1, %xmm5
    addsd %xmm1, %xmm5              /* 2s1 */
    movapd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C1312(%rip), %xmm6
    movapd %xmm1, %xmm7
    mulsd C4(%rip), %xmm7           /* 4s1 */
    movapd %xmm0, %xmm8
    subsd %xmm7, %xmm8
    movapd %xmm2, %xmm9
    mulsd C3(%rip), %xmm9           /* 3s2 */
    addsd %xmm9, %xmm8
    mulsd %xmm8, %xmm8
    mulsd C025(%rip), %xmm8
    addsd %xmm8, %xmm6
    movsd %xmm6, B1S(%rsp)

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movapd %xmm2, %xmm5
    addsd %xmm2, %xmm5              /* 2s2 */
    movapd %xmm1, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C1312(%rip), %xmm6
    movapd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    mulsd C025(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, B2S(%rsp)

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movapd %xmm3, %xmm5
    addsd %xmm3, %xmm5              /* 2s3 */
    movapd %xmm2, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C1312(%rip), %xmm6
    movapd %xmm2, %xmm7
    mulsd C3(%rip), %xmm7           /* 3s2 */
    movapd %xmm3, %xmm8
    mulsd C4(%rip), %xmm8           /* 4s3 */
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    mulsd C025(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, B3S(%rsp)

    /* tau = |b1-b3| */
    movsd B1S(%rsp), %xmm5
    subsd B3S(%rsp), %xmm5
    andpd ABSM(%rip), %xmm5
    movsd %xmm5, TAUS(%rsp)

    /* ck = 1 + tau/(bk + 1e-36) */
    movsd TAUS(%rsp), %xmm5
    movsd B1S(%rsp), %xmm6
    addsd C1E36(%rip), %xmm6
    movapd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    addsd ONE(%rip), %xmm7
    movsd %xmm7, CK1(%rsp)

    movsd TAUS(%rsp), %xmm5
    movsd B2S(%rsp), %xmm6
    addsd C1E36(%rip), %xmm6
    movapd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    addsd ONE(%rip), %xmm7
    movsd %xmm7, CK2(%rsp)

    movsd TAUS(%rsp), %xmm5
    movsd B3S(%rsp), %xmm6
    addsd C1E36(%rip), %xmm6
    movapd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    addsd ONE(%rip), %xmm7
    movsd %xmm7, CK3(%rsp)

    /* right weights, d = (0.1, 0.6, 0.3) */
    movsd CK1(%rsp), %xmm5
    mulsd DR1(%rip), %xmm5
    movsd CK2(%rsp), %xmm6
    mulsd DR2(%rip), %xmm6
    movsd CK3(%rsp), %xmm7
    mulsd DR3(%rip), %xmm7
    movapd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    divsd %xmm8, %xmm5
    divsd %xmm8, %xmm6
    divsd %xmm8, %xmm7
    movsd %xmm5, WR1(%rsp)
    movsd %xmm6, WR2(%rsp)
    movsd %xmm7, WR3(%rsp)

    /* left weights, d = (0.3, 0.6, 0.1) */
    movsd CK1(%rsp), %xmm5
    mulsd DL1(%rip), %xmm5
    movsd CK2(%rsp), %xmm6
    mulsd DL2(%rip), %xmm6
    movsd CK3(%rsp), %xmm7
    mulsd DL3(%rip), %xmm7
    movapd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    divsd %xmm8, %xmm5
    divsd %xmm8, %xmm6
    divsd %xmm8, %xmm7
    movsd %xmm5, WL1(%rsp)
    movsd %xmm6, WL2(%rsp)
    movsd %xmm7, WL3(%rsp)

    /* right raw r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6 */
    movapd %xmm0, %xmm5
    addsd %xmm0, %xmm5              /* 2s0 */
    movapd %xmm1, %xmm6
    mulsd C7(%rip), %xmm6           /* 7s1 */
    subsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd C11(%rip), %xmm6          /* 11s2 */
    addsd %xmm6, %xmm5
    mulsd WR1(%rsp), %xmm5
    divsd C6(%rip), %xmm5
    movapd %xmm2, %xmm6
    mulsd C5(%rip), %xmm6           /* 5s2 */
    subsd %xmm1, %xmm6              /* 5s2 - s1 */
    movapd %xmm3, %xmm7
    addsd %xmm3, %xmm7              /* 2s3 */
    addsd %xmm7, %xmm6
    mulsd WR2(%rsp), %xmm6
    divsd C6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    addsd %xmm2, %xmm6              /* 2s2 */
    movapd %xmm3, %xmm7
    mulsd C5(%rip), %xmm7           /* 5s3 */
    addsd %xmm7, %xmm6
    subsd %xmm4, %xmm6
    mulsd WR3(%rsp), %xmm6
    divsd C6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, RRS(%rsp)

    /* left raw l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6 */
    movapd %xmm1, %xmm5
    mulsd C5(%rip), %xmm5           /* 5s1 */
    subsd %xmm0, %xmm5              /* 5s1 - s0 */
    movapd %xmm2, %xmm6
    addsd %xmm2, %xmm6              /* 2s2 */
    addsd %xmm6, %xmm5
    mulsd WL1(%rsp), %xmm5
    divsd C6(%rip), %xmm5
    movapd %xmm1, %xmm6
    addsd %xmm1, %xmm6              /* 2s1 */
    movapd %xmm2, %xmm7
    mulsd C5(%rip), %xmm7           /* 5s2 */
    addsd %xmm7, %xmm6
    subsd %xmm3, %xmm6
    mulsd WL2(%rsp), %xmm6
    divsd C6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd C11(%rip), %xmm6          /* 11s2 */
    movapd %xmm3, %xmm7
    mulsd C7(%rip), %xmm7           /* 7s3 */
    subsd %xmm7, %xmm6
    movapd %xmm4, %xmm7
    addsd %xmm4, %xmm7              /* 2s4 */
    addsd %xmm7, %xmm6
    mulsd WL3(%rsp), %xmm6
    divsd C6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, LLS(%rsp)

    /* flattening mix: r = flat*r + (1-flat)*s2, same for l */
    movsd FLATV(%rsp), %xmm9
    movsd ONE(%rip), %xmm10
    subsd %xmm9, %xmm10
    mulsd %xmm2, %xmm10             /* (1-flat)*s2 */
    movsd RRS(%rsp), %xmm5
    mulsd %xmm9, %xmm5
    addsd %xmm10, %xmm5
    movsd %xmm5, RRS(%rsp)
    movsd LLS(%rsp), %xmm6
    mulsd %xmm9, %xmm6
    addsd %xmm10, %xmm6
    movsd %xmm6, LLS(%rsp)

    /* monotonicity: if (r-s2)*(s2-l) <= 0 then r = l = s2 */
    movsd RRS(%rsp), %xmm5
    movsd LLS(%rsp), %xmm6
    movapd %xmm5, %xmm7
    subsd %xmm2, %xmm7              /* r - s2 */
    movapd %xmm2, %xmm8
    subsd %xmm6, %xmm8              /* s2 - l */
    mulsd %xmm8, %xmm7
    ucomisd ZEROD(%rip), %xmm7
    ja 61f
    movapd %xmm2, %xmm5
    movapd %xmm2, %xmm6
61:
    movsd %xmm5, RN(%rsp,%r8,1)     /* right[c][k] */
    movsd %xmm6, STR(%rsp,%r8,1)    /* left[c][k]  */

    addq $8, %r8
    cmpq $56, %r8
    jb .Lkloop

    /* rho >= smalldens, p >= smallpres for left and right states */
    movsd STR(%rsp), %xmm0
    maxsd SDENS(%rsp), %xmm0
    movsd %xmm0, STR(%rsp)
    movsd STR+32(%rsp), %xmm0
    maxsd SPRS(%rsp), %xmm0
    movsd %xmm0, STR+32(%rsp)
    movsd RN(%rsp), %xmm0
    maxsd SDENS(%rsp), %xmm0
    movsd %xmm0, RN(%rsp)
    movsd RN+32(%rsp), %xmm0
    maxsd SPRS(%rsp), %xmm0
    movsd %xmm0, RN+32(%rsp)

    /* ---------- steps 3 & 4: flux of face f = c (only for c >= 0) ---------- */
    cmpq $0, %rbp
    jl .Lafterflux

    /* zero-flux test: any of rhoL, rhoR, pL, pR in (0, tiny) */
    xorpd %xmm1, %xmm1
    movsd STL(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe 11f
    ucomisd TINYS(%rsp), %xmm0
    jb .Lzero
11:
    movsd STR(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe 12f
    ucomisd TINYS(%rsp), %xmm0
    jb .Lzero
12:
    movsd STL+32(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe 13f
    ucomisd TINYS(%rsp), %xmm0
    jb .Lzero
13:
    movsd STR+32(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe 14f
    ucomisd TINYS(%rsp), %xmm0
    jb .Lzero
14:
    DERIVE STL, CSL, UAL, FAL
    DERIVE STR, CSR, UAR, FAR

    /* SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR) */
    movsd STL+8(%rsp), %xmm0
    subsd CSL(%rsp), %xmm0
    movsd STR+8(%rsp), %xmm1
    subsd CSR(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, SLV(%rsp)
    movsd STL+8(%rsp), %xmm0
    addsd CSL(%rsp), %xmm0
    movsd STR+8(%rsp), %xmm1
    addsd CSR(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, SRV(%rsp)

    /* hybrid selection */
    cmpq $0, HYBS(%rsp)
    je .Lstd
    cmpq $0, (%r14,%rbp,8)          /* shock[f] = shock of cell f-1 */
    jne .Lhyb
    cmpq $0, 8(%r14,%rbp,8)         /* shock[f+1] = shock of cell f */
    jne .Lhyb

.Lstd:
    xorpd %xmm1, %xmm1
    movsd SLV(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb .Lstar                       /* SL < 0 */
    leaq FAL(%rsp), %rdx            /* F = F_L */
    jmp .Lcopy

.Lhyb:
    xorpd %xmm1, %xmm1
    movsd SLV(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe 21f                         /* SL <= 0 */
    leaq FAL(%rsp), %rdx            /* F = F_L */
    jmp .Lcopy
21:
    movsd SRV(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae .Lhll                       /* SR >= 0 */
    leaq FAR(%rsp), %rdx            /* F = F_R */
    jmp .Lcopy

.Lhll:
    movsd SRV(%rsp), %xmm0
    subsd SLV(%rsp), %xmm0
    movsd %xmm0, DDV(%rsp)          /* SR-SL */
    movsd SRV(%rsp), %xmm0
    mulsd SLV(%rsp), %xmm0
    movsd %xmm0, SRSLS(%rsp)        /* SR*SL */
    xorl %ecx, %ecx
23:
    movsd FAL(%rsp,%rcx,8), %xmm1
    mulsd SRV(%rsp), %xmm1          /* SR*F_L */
    movsd FAR(%rsp,%rcx,8), %xmm2
    mulsd SLV(%rsp), %xmm2          /* SL*F_R */
    subsd %xmm2, %xmm1
    movsd UAR(%rsp,%rcx,8), %xmm3
    subsd UAL(%rsp,%rcx,8), %xmm3   /* U_R - U_L */
    mulsd SRSLS(%rsp), %xmm3
    addsd %xmm3, %xmm1
    divsd DDV(%rsp), %xmm1
    movsd %xmm1, FX(%rsp,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jb 23b
    jmp .Lvisc

.Lstar:
    /* qs numerator and denominator */
    movsd STR+8(%rsp), %xmm0        /* uR */
    movsd SRV(%rsp), %xmm1
    subsd %xmm0, %xmm1              /* SR-uR */
    movsd STR(%rsp), %xmm2
    mulsd %xmm0, %xmm2              /* rhoR*uR */
    mulsd %xmm1, %xmm2              /* rhoR*uR*(SR-uR) */
    movsd STL+8(%rsp), %xmm3        /* uL */
    movsd SLV(%rsp), %xmm4
    subsd %xmm3, %xmm4              /* SL-uL */
    movsd STL(%rsp), %xmm5
    mulsd %xmm3, %xmm5              /* rhoL*uL */
    mulsd %xmm4, %xmm5              /* rhoL*uL*(SL-uL) */
    subsd %xmm5, %xmm2
    addsd STL+32(%rsp), %xmm2       /* + pL */
    subsd STR+32(%rsp), %xmm2       /* - pR  => numerator */
    movsd STR(%rsp), %xmm5
    mulsd %xmm1, %xmm5              /* rhoR*(SR-uR) */
    movsd STL(%rsp), %xmm6
    mulsd %xmm4, %xmm6              /* rhoL*(SL-uL) */
    subsd %xmm6, %xmm5              /* denominator */
    movapd %xmm2, %xmm7
    divsd %xmm5, %xmm7              /* qs */
    movsd %xmm7, QSV(%rsp)
    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movapd %xmm7, %xmm8
    subsd %xmm3, %xmm8              /* qs-uL */
    mulsd %xmm8, %xmm6
    addsd STL+32(%rsp), %xmm6
    movsd %xmm6, PSV(%rsp)

    /* choose K and S */
    xorpd %xmm1, %xmm1
    movsd QSV(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb .Lstar_R                     /* qs < 0 */
    movsd SLV(%rsp), %xmm0
    movsd %xmm0, SSV(%rsp)
    leaq STL(%rsp), %rsi
    leaq UAL(%rsp), %rdi
    leaq FAL(%rsp), %rdx
    jmp .Lstar_go
.Lstar_R:
    movsd SRV(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb .Lstar_FR                    /* SR < 0 */
    movsd %xmm0, SSV(%rsp)
    leaq STR(%rsp), %rsi
    leaq UAR(%rsp), %rdi
    leaq FAR(%rsp), %rdx
    jmp .Lstar_go
.Lstar_FR:
    leaq FAR(%rsp), %rdx
    jmp .Lcopy

.Lstar_go:
    /* d = S - qs */
    movsd SSV(%rsp), %xmm0
    subsd QSV(%rsp), %xmm0
    movsd %xmm0, DDV(%rsp)
    movsd SSV(%rsp), %xmm8          /* S */
    movsd 8(%rsi), %xmm9            /* u_K */
    movapd %xmm8, %xmm10
    subsd %xmm9, %xmm10             /* S-u_K */
    movsd DDV(%rsp), %xmm11         /* d */
    /* Us0 = rho_K*(S-u_K)/d */
    movsd 0(%rsi), %xmm12
    mulsd %xmm10, %xmm12
    divsd %xmm11, %xmm12
    movsd %xmm12, USTAR(%rsp)
    /* Us1 = Us0*qs */
    movapd %xmm12, %xmm13
    mulsd QSV(%rsp), %xmm13
    movsd %xmm13, USTAR+8(%rsp)
    /* Us2 = rho_K*v_K*(S-u_K)/d */
    movsd 0(%rsi), %xmm13
    mulsd 16(%rsi), %xmm13
    mulsd %xmm10, %xmm13
    divsd %xmm11, %xmm13
    movsd %xmm13, USTAR+16(%rsp)
    /* Us3 = rho_K*w_K*(S-u_K)/d */
    movsd 0(%rsi), %xmm13
    mulsd 24(%rsi), %xmm13
    mulsd %xmm10, %xmm13
    divsd %xmm11, %xmm13
    movsd %xmm13, USTAR+24(%rsp)
    /* Us4 = E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d */
    movsd 32(%rdi), %xmm13
    mulsd %xmm10, %xmm13
    divsd %xmm11, %xmm13
    movsd PSV(%rsp), %xmm14
    mulsd QSV(%rsp), %xmm14
    movsd 32(%rsi), %xmm15
    mulsd %xmm9, %xmm15
    subsd %xmm15, %xmm14
    divsd %xmm11, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, USTAR+32(%rsp)
    /* F = F_K + S*(U* - U_K) */
    xorl %ecx, %ecx
28:
    movsd USTAR(%rsp,%rcx,8), %xmm0
    subsd (%rdi,%rcx,8), %xmm0
    mulsd %xmm8, %xmm0
    addsd (%rdx,%rcx,8), %xmm0
    movsd %xmm0, FX(%rsp,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jb 28b
    jmp .Lvisc

.Lzero:
    xorpd %xmm0, %xmm0
    xorl %ecx, %ecx
24:
    movsd %xmm0, FX(%rsp,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jb 24b
    jmp .Lvisc

/* copy the 5 components at (%rdx) into FX */
.Lcopy:
    xorl %ecx, %ecx
25:
    movsd (%rdx,%rcx,8), %xmm0
    movsd %xmm0, FX(%rsp,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jb 25b
    jmp .Lvisc

.Lvisc:
    /* rA = q + 56*f + 168 (cell f-1), rB = rA + 56 (cell f) */
    imulq $56, %rbp, %rax
    leaq 168(%r15,%rax,1), %rax
    leaq 56(%rax), %rcx
    /* nu = cvisc * max(uA - uB, 0) */
    movsd 8(%rax), %xmm0
    subsd 8(%rcx), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd CVIS(%rsp), %xmm0
    movsd %xmm0, NUV(%rsp)
    CVEC %rax, CAS
    CVEC %rcx, CBS
    movsd NUV(%rsp), %xmm0
    imulq $40, %rbp, %rdi
    addq %rbx, %rdi                 /* &flux[5*f] */
    xorl %ecx, %ecx
26:
    movsd CAS(%rsp,%rcx,8), %xmm1
    subsd CBS(%rsp,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd FX(%rsp,%rcx,8), %xmm1
    movsd %xmm1, (%rdi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jb 26b

.Lafterflux:
    /* left[c-1] := right[c-1]: carry the right state forward */
    xorl %r8d, %r8d
27:
    movsd RN(%rsp,%r8,1), %xmm0
    movsd %xmm0, STL(%rsp,%r8,1)
    addq $8, %r8
    cmpq $56, %r8
    jb 27b

    incq %rbp
    cmpq %r13, %rbp
    jle .Lcloop

    addq $FRAME, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %rbp
    popq %rbx
    ret

    .size spark_faceflux, .-spark_faceflux

/* ---------- constants ---------- */
    .section .rodata
    .p2align 4
ABSM:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .p2align 3
ONE:    .double 1.0
ZEROD:  .double 0.0
C05:    .double 0.5
C025:   .double 0.25
C1312:  .double 1.0833333333333333
C1E36:  .double 1e-36
C1E99:  .double 1e-99
C085:   .double 0.85
C075:   .double 0.75
C3:     .double 3.0
C4:     .double 4.0
C5:     .double 5.0
C6:     .double 6.0
C7:     .double 7.0
C11:    .double 11.0
DR1:    .double 0.1
DR2:    .double 0.6
DR3:    .double 0.3
DL1:    .double 0.3
DL2:    .double 0.6
DL3:    .double 0.1

    .section .note.GNU-stack,"",@progbits
