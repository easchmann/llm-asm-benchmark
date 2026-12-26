/* ni_faceflux -- WENO-Z reconstruction + HLLC/hybrid Riemann flux, x-direction */
    .text
    .globl ni_faceflux
    .type  ni_faceflux, @function

/* ---- stack frame layout ---- */
    .equ VL,      0        /* face-left state (7 doubles)  */
    .equ VR,      56       /* face-right state (7 doubles) */
    .equ FAO,     112      /* f_A */
    .equ OMAO,    120      /* 1 - f_A */
    .equ FBO,     128      /* f_B */
    .equ OMBO,    136      /* 1 - f_B */
    .equ SLL,     144      /* S_L */
    .equ SRR,     152      /* S_R */
    .equ ELL,     160      /* E_L */
    .equ ERR,     168      /* E_R */
    .equ QQ,      176      /* q star */
    .equ PPS,     184      /* p star */
    .equ DL,      192      /* D_L */
    .equ DR,      200      /* D_R */
    .equ U1L,     208      /* U*_L,1 */
    .equ U1R,     216      /* U*_R,1 */
    .equ FL,      224      /* F_L (5 doubles) */
    .equ FRT,     264      /* F_R (5 doubles) */
    .equ OUT,     304      /* F^R (5 doubles) */
    .equ HYB,     344
    .equ ATINY,   352
    .equ ASD,     360
    .equ ASP,     368
    .equ ACV,     376
    .equ FRAMESZ, 384

    .section .rodata
    .balign 16
LETA:    .double 1e-99
LE36:    .double 1e-36
LZERO:   .double 0.0
LONE:    .double 1.0
LTWO:    .double 2.0
LHALF:   .double 0.5
LQUART:  .double 0.25
LTHIRD:  .double 0.3333333333333333
LSIX:    .double 0.16666666666666666
LSEV6:   .double 1.1666666666666667      /* 7/6  */
LFIV6:   .double 0.8333333333333334      /* 5/6  */
LELV6:   .double 1.8333333333333333      /* 11/6 */
LT13:    .double 1.0833333333333333      /* 13/12 */
LG1:     .double 0.1
LG2:     .double 0.6
LG3:     .double 0.3
LO85:    .double 0.85
L075:    .double 0.75
    .balign 16
LABS:    .quad 0x7fffffffffffffff
         .quad 0x7fffffffffffffff

    .text
/* ------------------------------------------------------------------
   RECV vo, slotA, slotB :
   WENO-Z reconstruction of variable at byte offset vo within a cell
   for cells A = f-1 (writes q+_A to slotA(%rsp)) and
                   B = f   (writes q-_B to slotB(%rsp)).
   Uses f_A/omA/f_B/omB from the stack. Clobbers xmm0-15.            */
.macro RECV vo, slotA, slotB
    /* ---- cell A = f-1 : loads qm3 qm2 qm1 q0 qp1 ---- */
    movsd \vo-168(%rsi,%r10), %xmm0
    movsd \vo-112(%rsi,%r10), %xmm1
    movsd \vo-56(%rsi,%r10), %xmm2
    movsd \vo(%rsi,%r10), %xmm3
    movsd \vo+56(%rsi,%r10), %xmm4
    /* beta1 */
    movapd %xmm1, %xmm6
    mulsd LTWO(%rip), %xmm6              /* 2*qm2 */
    movapd %xmm0, %xmm7
    addsd %xmm2, %xmm7
    subsd %xmm6, %xmm7                   /* t = qm3-2qm2+qm1 */
    addsd %xmm6, %xmm6                   /* 4*qm2 */
    movapd %xmm2, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm2, %xmm8                   /* 3*qm1 */
    movapd %xmm0, %xmm9
    subsd %xmm6, %xmm9
    addsd %xmm8, %xmm9                   /* s */
    mulsd %xmm7, %xmm7
    mulsd %xmm9, %xmm9
    mulsd LT13(%rip), %xmm7
    mulsd LQUART(%rip), %xmm9
    addsd %xmm9, %xmm7
    movapd %xmm7, %xmm5                  /* b1A */
    /* beta2 */
    movapd %xmm2, %xmm8
    addsd %xmm8, %xmm8                   /* 2*qm1 */
    movapd %xmm1, %xmm9
    subsd %xmm8, %xmm9
    addsd %xmm3, %xmm9                   /* t */
    movapd %xmm1, %xmm10
    subsd %xmm3, %xmm10                  /* s */
    mulsd %xmm9, %xmm9
    mulsd %xmm10, %xmm10
    mulsd LT13(%rip), %xmm9
    mulsd LQUART(%rip), %xmm10
    addsd %xmm10, %xmm9
    movapd %xmm9, %xmm6                  /* b2A */
    /* beta3 */
    movapd %xmm3, %xmm8
    addsd %xmm8, %xmm8                   /* 2*q0 */
    movapd %xmm2, %xmm9
    subsd %xmm8, %xmm9
    addsd %xmm4, %xmm9                   /* t */
    movapd %xmm2, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm2, %xmm8                   /* 3*qm1 */
    movapd %xmm3, %xmm10
    addsd %xmm10, %xmm10
    addsd %xmm10, %xmm10                 /* 4*q0 */
    movapd %xmm4, %xmm11
    addsd %xmm8, %xmm11
    subsd %xmm10, %xmm11                 /* s */
    mulsd %xmm9, %xmm9
    mulsd %xmm11, %xmm11
    mulsd LT13(%rip), %xmm9
    mulsd LQUART(%rip), %xmm11
    addsd %xmm11, %xmm9
    movapd %xmm9, %xmm7                  /* b3A */
    /* tau5 */
    movapd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd LABS(%rip), %xmm8              /* tau5A */
    /* ---- plus branch: omega^+ P, q+_A ---- */
    movapd %xmm0, %xmm10                 /* PA1 */
    mulsd LTHIRD(%rip), %xmm10
    movapd %xmm1, %xmm11
    mulsd LSEV6(%rip), %xmm11
    subsd %xmm11, %xmm10
    movapd %xmm2, %xmm11
    mulsd LELV6(%rip), %xmm11
    addsd %xmm11, %xmm10
    movapd %xmm5, %xmm11
    addsd LE36(%rip), %xmm11
    movapd %xmm8, %xmm12                 /* a1p */
    divsd %xmm11, %xmm12
    addsd LONE(%rip), %xmm12
    mulsd LG1(%rip), %xmm12
    movapd %xmm12, %xmm13                /* num */
    mulsd %xmm10, %xmm13
    movapd %xmm12, %xmm14                /* sum */
    movapd %xmm1, %xmm15                 /* PA2 */
    mulsd LFIV6(%rip), %xmm15
    movapd %xmm2, %xmm10
    mulsd LSIX(%rip), %xmm10
    subsd %xmm10, %xmm15
    movapd %xmm3, %xmm10
    mulsd LTHIRD(%rip), %xmm10
    addsd %xmm10, %xmm15
    movapd %xmm6, %xmm11
    addsd LE36(%rip), %xmm11
    movapd %xmm8, %xmm12                 /* a2p */
    divsd %xmm11, %xmm12
    addsd LONE(%rip), %xmm12
    mulsd LG2(%rip), %xmm12
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm13
    addsd %xmm12, %xmm14
    movapd %xmm2, %xmm15                 /* PA3 */
    mulsd LTHIRD(%rip), %xmm15
    movapd %xmm3, %xmm10
    mulsd LFIV6(%rip), %xmm10
    addsd %xmm10, %xmm15
    movapd %xmm4, %xmm10
    mulsd LSIX(%rip), %xmm10
    subsd %xmm10, %xmm15
    movapd %xmm7, %xmm11
    addsd LE36(%rip), %xmm11
    movapd %xmm8, %xmm12                 /* a3p */
    divsd %xmm11, %xmm12
    addsd LONE(%rip), %xmm12
    mulsd LG3(%rip), %xmm12
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm13
    addsd %xmm12, %xmm14
    divsd %xmm14, %xmm13                 /* WENO raw */
    mulsd FAO(%rsp), %xmm13              /* f_A * raw */
    movapd %xmm2, %xmm10
    mulsd OMAO(%rsp), %xmm10             /* (1-f_A)*q0 */
    addsd %xmm10, %xmm13
    movsd %xmm13, \slotA(%rsp)           /* q+_A */
    /* ---- minus branch: omega^- M, q-_A (only needed for limiter) ---- */
    movapd %xmm1, %xmm15                 /* MA1 */
    mulsd LFIV6(%rip), %xmm15
    movapd %xmm0, %xmm10
    mulsd LSIX(%rip), %xmm10
    subsd %xmm10, %xmm15
    movapd %xmm2, %xmm10
    mulsd LTHIRD(%rip), %xmm10
    addsd %xmm10, %xmm15
    movapd %xmm5, %xmm11
    addsd LE36(%rip), %xmm11
    movapd %xmm8, %xmm12                 /* a1m */
    divsd %xmm11, %xmm12
    addsd LONE(%rip), %xmm12
    mulsd LG3(%rip), %xmm12
    movapd %xmm12, %xmm13
    mulsd %xmm15, %xmm13
    movapd %xmm12, %xmm14
    movapd %xmm1, %xmm15                 /* MA2 */
    mulsd LTHIRD(%rip), %xmm15
    movapd %xmm2, %xmm10
    mulsd LFIV6(%rip), %xmm10
    addsd %xmm10, %xmm15
    movapd %xmm3, %xmm10
    mulsd LSIX(%rip), %xmm10
    subsd %xmm10, %xmm15
    movapd %xmm6, %xmm11
    addsd LE36(%rip), %xmm11
    movapd %xmm8, %xmm12                 /* a2m */
    divsd %xmm11, %xmm12
    addsd LONE(%rip), %xmm12
    mulsd LG2(%rip), %xmm12
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm13
    addsd %xmm12, %xmm14
    movapd %xmm2, %xmm15                 /* MA3 */
    mulsd LELV6(%rip), %xmm15
    movapd %xmm3, %xmm10
    mulsd LSEV6(%rip), %xmm10
    subsd %xmm10, %xmm15
    movapd %xmm4, %xmm10
    mulsd LTHIRD(%rip), %xmm10
    addsd %xmm10, %xmm15
    movapd %xmm7, %xmm11
    addsd LE36(%rip), %xmm11
    movapd %xmm8, %xmm12                 /* a3m */
    divsd %xmm11, %xmm12
    addsd LONE(%rip), %xmm12
    mulsd LG1(%rip), %xmm12
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm13
    addsd %xmm12, %xmm14
    divsd %xmm14, %xmm13
    mulsd FAO(%rsp), %xmm13
    movapd %xmm2, %xmm10
    mulsd OMAO(%rsp), %xmm10
    addsd %xmm10, %xmm13                 /* q-_A */
    /* limiter: (q+ - q0)(q0 - q-) <= 0 -> both q0 */
    movsd \slotA(%rsp), %xmm14
    movapd %xmm14, %xmm15
    subsd %xmm2, %xmm15
    movapd %xmm2, %xmm12
    subsd %xmm13, %xmm12
    mulsd %xmm12, %xmm15
    comisd LZERO(%rip), %xmm15
    ja .LNLA\@
    movsd %xmm2, \slotA(%rsp)
.LNLA\@:
    /* ---- cell B = f : loads qm2 qm1 q0 qp1 qp2 ---- */
    movsd \vo-112(%rsi,%r10), %xmm0
    movsd \vo-56(%rsi,%r10), %xmm1
    movsd \vo(%rsi,%r10), %xmm2
    movsd \vo+56(%rsi,%r10), %xmm3
    movsd \vo+112(%rsi,%r10), %xmm4
    /* beta1 (B) */
    movapd %xmm1, %xmm8
    mulsd LTWO(%rip), %xmm8
    movapd %xmm0, %xmm9
    addsd %xmm2, %xmm9
    subsd %xmm8, %xmm9
    addsd %xmm8, %xmm8
    movapd %xmm2, %xmm10
    addsd %xmm10, %xmm10
    addsd %xmm2, %xmm10
    movapd %xmm0, %xmm11
    subsd %xmm8, %xmm11
    addsd %xmm10, %xmm11
    mulsd %xmm9, %xmm9
    mulsd %xmm11, %xmm11
    mulsd LT13(%rip), %xmm9
    mulsd LQUART(%rip), %xmm11
    addsd %xmm11, %xmm9
    movapd %xmm9, %xmm5                  /* b1B */
    /* beta2 (B) */
    movapd %xmm2, %xmm8
    addsd %xmm8, %xmm8
    movapd %xmm1, %xmm9
    subsd %xmm8, %xmm9
    addsd %xmm3, %xmm9
    movapd %xmm1, %xmm10
    subsd %xmm3, %xmm10
    mulsd %xmm9, %xmm9
    mulsd %xmm10, %xmm10
    mulsd LT13(%rip), %xmm9
    mulsd LQUART(%rip), %xmm10
    addsd %xmm10, %xmm9
    movapd %xmm9, %xmm6                  /* b2B */
    /* beta3 (B) */
    movapd %xmm3, %xmm8
    addsd %xmm8, %xmm8
    movapd %xmm2, %xmm9
    subsd %xmm8, %xmm9
    addsd %xmm4, %xmm9
    movapd %xmm2, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm2, %xmm8
    movapd %xmm3, %xmm10
    addsd %xmm10, %xmm10
    addsd %xmm10, %xmm10
    movapd %xmm4, %xmm11
    addsd %xmm8, %xmm11
    subsd %xmm10, %xmm11
    mulsd %xmm9, %xmm9
    mulsd %xmm11, %xmm11
    mulsd LT13(%rip), %xmm9
    mulsd LQUART(%rip), %xmm11
    addsd %xmm11, %xmm9
    movapd %xmm9, %xmm7                  /* b3B */
    movapd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd LABS(%rip), %xmm8              /* tau5B */
    /* ---- plus branch (for B limiter) ---- */
    movapd %xmm0, %xmm10                 /* PB1 */
    mulsd LTHIRD(%rip), %xmm10
    movapd %xmm1, %xmm11
    mulsd LSEV6(%rip), %xmm11
    subsd %xmm11, %xmm10
    movapd %xmm2, %xmm11
    mulsd LELV6(%rip), %xmm11
    addsd %xmm11, %xmm10
    movapd %xmm5, %xmm11
    addsd LE36(%rip), %xmm11
    movapd %xmm8, %xmm12
    divsd %xmm11, %xmm12
    addsd LONE(%rip), %xmm12
    mulsd LG1(%rip), %xmm12
    movapd %xmm12, %xmm13
    mulsd %xmm10, %xmm13
    movapd %xmm12, %xmm14
    movapd %xmm2, %xmm15                 /* PB2 */
    mulsd LFIV6(%rip), %xmm15
    movapd %xmm1, %xmm10
    mulsd LSIX(%rip), %xmm10
    subsd %xmm10, %xmm15
    movapd %xmm3, %xmm10
    mulsd LTHIRD(%rip), %xmm10
    addsd %xmm10, %xmm15
    movapd %xmm6, %xmm11
    addsd LE36(%rip), %xmm11
    movapd %xmm8, %xmm12
    divsd %xmm11, %xmm12
    addsd LONE(%rip), %xmm12
    mulsd LG2(%rip), %xmm12
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm13
    addsd %xmm12, %xmm14
    movapd %xmm2, %xmm15                 /* PB3 */
    mulsd LTHIRD(%rip), %xmm15
    movapd %xmm3, %xmm10
    mulsd LFIV6(%rip), %xmm10
    addsd %xmm10, %xmm15
    movapd %xmm4, %xmm10
    mulsd LSIX(%rip), %xmm10
    subsd %xmm10, %xmm15
    movapd %xmm7, %xmm11
    addsd LE36(%rip), %xmm11
    movapd %xmm8, %xmm12
    divsd %xmm11, %xmm12
    addsd LONE(%rip), %xmm12
    mulsd LG3(%rip), %xmm12
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm13
    addsd %xmm12, %xmm14
    divsd %xmm14, %xmm13
    mulsd FBO(%rsp), %xmm13
    movapd %xmm2, %xmm10
    mulsd OMBO(%rsp), %xmm10
    addsd %xmm10, %xmm13                 /* q+_B */
    movapd %xmm13, %xmm15
    /* ---- minus branch: q-_B ---- */
    movapd %xmm0, %xmm10                 /* MB1 */
    mulsd LSIX(%rip), %xmm10
    movapd %xmm1, %xmm11
    mulsd LFIV6(%rip), %xmm11
    subsd %xmm10, %xmm11
    movapd %xmm2, %xmm10
    mulsd LTHIRD(%rip), %xmm10
    addsd %xmm10, %xmm11
    movapd %xmm5, %xmm10
    addsd LE36(%rip), %xmm10
    movapd %xmm8, %xmm12
    divsd %xmm10, %xmm12
    addsd LONE(%rip), %xmm12
    mulsd LG3(%rip), %xmm12
    movapd %xmm12, %xmm13
    mulsd %xmm11, %xmm13
    movapd %xmm12, %xmm14
    movapd %xmm1, %xmm10                 /* MB2 */
    mulsd LTHIRD(%rip), %xmm10
    movapd %xmm2, %xmm11
    mulsd LFIV6(%rip), %xmm11
    addsd %xmm10, %xmm11
    movapd %xmm3, %xmm10
    mulsd LSIX(%rip), %xmm10
    subsd %xmm10, %xmm11
    movapd %xmm6, %xmm10
    addsd LE36(%rip), %xmm10
    movapd %xmm8, %xmm12
    divsd %xmm10, %xmm12
    addsd LONE(%rip), %xmm12
    mulsd LG2(%rip), %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm13
    addsd %xmm12, %xmm14
    movapd %xmm2, %xmm10                 /* MB3 */
    mulsd LELV6(%rip), %xmm10
    movapd %xmm3, %xmm11
    mulsd LSEV6(%rip), %xmm11
    subsd %xmm11, %xmm10
    movapd %xmm4, %xmm11
    mulsd LTHIRD(%rip), %xmm11
    addsd %xmm11, %xmm10
    movapd %xmm7, %xmm11
    addsd LE36(%rip), %xmm11
    movapd %xmm8, %xmm12
    divsd %xmm11, %xmm12
    addsd LONE(%rip), %xmm12
    mulsd LG1(%rip), %xmm12
    mulsd %xmm12, %xmm10
    addsd %xmm10, %xmm13
    addsd %xmm12, %xmm14
    divsd %xmm14, %xmm13
    mulsd FBO(%rsp), %xmm13
    movapd %xmm2, %xmm10
    mulsd OMBO(%rsp), %xmm10
    addsd %xmm10, %xmm13                 /* q-_B */
    /* limiter for B */
    movapd %xmm15, %xmm14
    subsd %xmm2, %xmm14
    movapd %xmm2, %xmm12
    subsd %xmm13, %xmm12
    mulsd %xmm12, %xmm14
    comisd LZERO(%rip), %xmm14
    ja .LNLB\@
    movsd %xmm2, \slotB(%rsp)
    jmp .LDNB\@
.LNLB\@:
    movsd %xmm13, \slotB(%rsp)
.LDNB\@:
.endm

    .p2align 4
ni_faceflux:
    subq $FRAMESZ, %rsp
    /* save scalar args */
    movq  %rcx, HYB(%rsp)
    movsd %xmm0, ATINY(%rsp)
    movsd %xmm1, ASD(%rsp)
    movsd %xmm2, ASP(%rsp)
    movsd %xmm3, ACV(%rsp)
    /* r9 = n+1 faces, r10 = 56*f (q offset), r8 = flux ptr, rdx = shock ptr */
    leaq  1(%rdi), %r9
    xorl  %r10d, %r10d
.LOOP:
    /* ---------------- flattening ---------------- */
    movsd 32(%rsi,%r10), %xmm0           /* p_{f-3} */
    movsd 88(%rsi,%r10), %xmm1           /* p_{f-2} */
    movsd 144(%rsi,%r10), %xmm2          /* p_{f-1} */
    movsd 200(%rsi,%r10), %xmm3          /* p_f     */
    movsd 256(%rsi,%r10), %xmm4          /* p_{f+1} */
    movsd 312(%rsi,%r10), %xmm5          /* p_{f+2} */
    /* cell A = f-1 */
    movsd %xmm3, %xmm6
    subsd %xmm1, %xmm6
    andpd LABS(%rip), %xmm6              /* dp_A */
    movsd %xmm4, %xmm7
    subsd %xmm0, %xmm7
    andpd LABS(%rip), %xmm7
    maxsd LETA(%rip), %xmm7              /* den */
    movsd 152(%rsi,%r10), %xmm9          /* gamma_{f-1} */
    mulsd %xmm2, %xmm9                   /* gamma*p_{f-1} */
    movsd %xmm6, %xmm8
    divsd %xmm7, %xmm8                   /* b_A */
    movsd LO85(%rip), %xmm10
    movapd %xmm10, %xmm11
    subsd %xmm8, %xmm11                  /* 0.85-b */
    subsd L075(%rip), %xmm10             /* 0.85-0.75 */
    divsd %xmm10, %xmm11
    minsd LONE(%rip), %xmm11
    maxsd LZERO(%rip), %xmm11            /* a_A */
    divsd %xmm9, %xmm6                   /* Z_A */
    movsd L075(%rip), %xmm10
    subsd %xmm6, %xmm10                  /* 0.75-Z */
    movsd L075(%rip), %xmm12
    subsd LQUART(%rip), %xmm12           /* 0.75-0.25 */
    divsd %xmm12, %xmm10
    minsd LONE(%rip), %xmm10
    movsd 176(%rsi,%r10), %xmm13         /* u_f */
    comisd 120(%rsi,%r10), %xmm13        /* u_f < u_{f-1} ? */
    jb .FLMA
    movsd LONE(%rip), %xmm14
    jmp .FLMD
.FLMA:
    maxsd %xmm10, %xmm11
    movsd %xmm11, %xmm14
.FLMD:
    movsd %xmm14, FAO(%rsp)              /* f_A */
    movsd LONE(%rip), %xmm13
    subsd %xmm14, %xmm13
    movsd %xmm13, OMAO(%rsp)
    /* cell B = f */
    movsd %xmm4, %xmm6
    subsd %xmm2, %xmm6
    andpd LABS(%rip), %xmm6              /* dp_B */
    movsd %xmm5, %xmm7
    subsd %xmm1, %xmm7
    andpd LABS(%rip), %xmm7
    maxsd LETA(%rip), %xmm7
    movsd 208(%rsi,%r10), %xmm9          /* gamma_f */
    mulsd %xmm3, %xmm9                   /* gamma*p_f */
    movsd %xmm6, %xmm8
    divsd %xmm7, %xmm8                   /* b_B */
    movsd LO85(%rip), %xmm10
    movapd %xmm10, %xmm11
    subsd %xmm8, %xmm11
    subsd L075(%rip), %xmm10
    divsd %xmm10, %xmm11
    minsd LONE(%rip), %xmm11
    maxsd LZERO(%rip), %xmm11            /* a_B */
    divsd %xmm9, %xmm6                   /* Z_B */
    movsd L075(%rip), %xmm10
    subsd %xmm6, %xmm10
    movsd L075(%rip), %xmm12
    subsd LQUART(%rip), %xmm12
    divsd %xmm12, %xmm10
    minsd LONE(%rip), %xmm10
    movsd 232(%rsi,%r10), %xmm13         /* u_{f+1} */
    comisd 176(%rsi,%r10), %xmm13        /* u_{f+1} < u_f ? */
    jb .FLMB
    movsd LONE(%rip), %xmm14
    jmp .FLME
.FLMB:
    maxsd %xmm10, %xmm11
    movsd %xmm11, %xmm14
.FLME:
    movsd %xmm14, FBO(%rsp)              /* f_B */
    movsd LONE(%rip), %xmm13
    subsd %xmm14, %xmm13
    movsd %xmm13, OMBO(%rsp)

    /* ---------------- WENO-Z reconstruction of all 7 variables ---------- */
    RECV 168, 0,  56        /* rho    */
    RECV 176, 8,  64        /* u      */
    RECV 184, 16, 72        /* v      */
    RECV 192, 24, 80        /* w      */
    RECV 200, 32, 88        /* p      */
    RECV 208, 40, 96        /* gamma  */
    RECV 216, 48, 104       /* eps    */

    /* ---------------- floor density/pressure of face states ------------- */
    movsd VL(%rsp), %xmm0
    maxsd ASD(%rsp), %xmm0
    movsd %xmm0, VL(%rsp)
    movsd VR(%rsp), %xmm0
    maxsd ASD(%rsp), %xmm0
    movsd %xmm0, VR(%rsp)
    movsd VL+32(%rsp), %xmm0
    maxsd ASP(%rsp), %xmm0
    movsd %xmm0, VL+32(%rsp)
    movsd VR+32(%rsp), %xmm0
    maxsd ASP(%rsp), %xmm0
    movsd %xmm0, VR+32(%rsp)

    /* ---------------- degenerate states -> zero flux -------------------- */
    movsd VL(%rsp), %xmm0
    comisd ATINY(%rsp), %xmm0
    jb .DEGEN
    movsd VL+32(%rsp), %xmm0
    comisd ATINY(%rsp), %xmm0
    jb .DEGEN
    movsd VR(%rsp), %xmm0
    comisd ATINY(%rsp), %xmm0
    jb .DEGEN
    movsd VR+32(%rsp), %xmm0
    comisd ATINY(%rsp), %xmm0
    jb .DEGEN

    /* ---------------- common quantities --------------------------------- */
    movsd VL+40(%rsp), %xmm0             /* gamma_L */
    mulsd VL+32(%rsp), %xmm0
    divsd VL(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0                  /* c_L */
    movsd VR+40(%rsp), %xmm1
    mulsd VR+32(%rsp), %xmm1
    divsd VR(%rsp), %xmm1
    sqrtsd %xmm1, %xmm1                  /* c_R */
    movsd VL+8(%rsp), %xmm2
    subsd %xmm0, %xmm2
    movsd VR+8(%rsp), %xmm3
    subsd %xmm1, %xmm3
    minsd %xmm3, %xmm2
    movsd %xmm2, SLL(%rsp)               /* S_L */
    movsd VL+8(%rsp), %xmm4
    addsd %xmm0, %xmm4
    movsd VR+8(%rsp), %xmm5
    addsd %xmm1, %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, SRR(%rsp)               /* S_R */
    /* E_L */
    movsd VL+8(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    movsd VL+16(%rsp), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd VL+24(%rsp), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd VL(%rsp), %xmm6
    mulsd LHALF(%rip), %xmm6
    addsd VL+48(%rsp), %xmm6
    movsd %xmm6, ELL(%rsp)
    /* E_R */
    movsd VR+8(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    movsd VR+16(%rsp), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd VR+24(%rsp), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd VR(%rsp), %xmm6
    mulsd LHALF(%rip), %xmm6
    addsd VR+48(%rsp), %xmm6
    movsd %xmm6, ERR(%rsp)
    /* F_L */
    movsd VL(%rsp), %xmm8
    mulsd VL+8(%rsp), %xmm8
    movsd %xmm8, FL(%rsp)
    movsd VL+8(%rsp), %xmm8
    mulsd %xmm8, %xmm8
    mulsd VL(%rsp), %xmm8
    addsd VL+32(%rsp), %xmm8
    movsd %xmm8, FL+8(%rsp)
    movsd VL(%rsp), %xmm8
    mulsd VL+8(%rsp), %xmm8
    mulsd VL+16(%rsp), %xmm8
    movsd %xmm8, FL+16(%rsp)
    movsd VL(%rsp), %xmm8
    mulsd VL+8(%rsp), %xmm8
    mulsd VL+24(%rsp), %xmm8
    movsd %xmm8, FL+24(%rsp)
    movsd ELL(%rsp), %xmm8
    addsd VL+32(%rsp), %xmm8
    mulsd VL+8(%rsp), %xmm8
    movsd %xmm8, FL+32(%rsp)
    /* F_R */
    movsd VR(%rsp), %xmm8
    mulsd VR+8(%rsp), %xmm8
    movsd %xmm8, FRT(%rsp)
    movsd VR+8(%rsp), %xmm8
    mulsd %xmm8, %xmm8
    mulsd VR(%rsp), %xmm8
    addsd VR+32(%rsp), %xmm8
    movsd %xmm8, FRT+8(%rsp)
    movsd VR(%rsp), %xmm8
    mulsd VR+8(%rsp), %xmm8
    mulsd VR+16(%rsp), %xmm8
    movsd %xmm8, FRT+16(%rsp)
    movsd VR(%rsp), %xmm8
    mulsd VR+8(%rsp), %xmm8
    mulsd VR+24(%rsp), %xmm8
    movsd %xmm8, FRT+24(%rsp)
    movsd ERR(%rsp), %xmm8
    addsd VR+32(%rsp), %xmm8
    mulsd VR+8(%rsp), %xmm8
    movsd %xmm8, FRT+32(%rsp)

    /* ---------------- hybrid vs HLLC dispatch --------------------------- */
    cmpq $0, HYB(%rsp)
    je .DOHLLC
    mov (%rdx), %rax                     /* shock flag of cell A */
    or  8(%rdx), %rax                    /* shock flag of cell B */
    jz  .DOHLLC
    /* ---- hybrid flux ---- */
    movsd SLL(%rsp), %xmm0
    comisd LZERO(%rip), %xmm0
    ja  .CPYL                            /* S_L > 0 -> F_L */
    movsd SRR(%rsp), %xmm0
    comisd LZERO(%rip), %xmm0
    jb  .CPYR                            /* S_R < 0 -> F_R */
    movsd SRR(%rsp), %xmm9               /* denom = S_R - S_L */
    subsd SLL(%rsp), %xmm9
    movsd SRR(%rsp), %xmm10              /* prod = S_R*S_L */
    mulsd SLL(%rsp), %xmm10
    /* comp 0 : rho_R - rho_L */
    movsd VR(%rsp), %xmm0
    subsd VL(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd SRR(%rsp), %xmm1
    mulsd FL(%rsp), %xmm1
    movsd SLL(%rsp), %xmm2
    mulsd FRT(%rsp), %xmm2
    subsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    divsd %xmm9, %xmm1
    movsd %xmm1, OUT(%rsp)
    /* comp 1 : rho_R u_R - rho_L u_L */
    movsd VR(%rsp), %xmm0
    mulsd VR+8(%rsp), %xmm0
    movsd VL(%rsp), %xmm1
    mulsd VL+8(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    movsd SRR(%rsp), %xmm1
    mulsd FL+8(%rsp), %xmm1
    movsd SLL(%rsp), %xmm2
    mulsd FRT+8(%rsp), %xmm2
    subsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    divsd %xmm9, %xmm1
    movsd %xmm1, OUT+8(%rsp)
    /* comp 2 */
    movsd VR(%rsp), %xmm0
    mulsd VR+16(%rsp), %xmm0
    movsd VL(%rsp), %xmm1
    mulsd VL+16(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    movsd SRR(%rsp), %xmm1
    mulsd FL+16(%rsp), %xmm1
    movsd SLL(%rsp), %xmm2
    mulsd FRT+16(%rsp), %xmm2
    subsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    divsd %xmm9, %xmm1
    movsd %xmm1, OUT+16(%rsp)
    /* comp 3 */
    movsd VR(%rsp), %xmm0
    mulsd VR+24(%rsp), %xmm0
    movsd VL(%rsp), %xmm1
    mulsd VL+24(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    movsd SRR(%rsp), %xmm1
    mulsd FL+24(%rsp), %xmm1
    movsd SLL(%rsp), %xmm2
    mulsd FRT+24(%rsp), %xmm2
    subsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    divsd %xmm9, %xmm1
    movsd %xmm1, OUT+24(%rsp)
    /* comp 4 : E_R - E_L */
    movsd ERR(%rsp), %xmm0
    subsd ELL(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd SRR(%rsp), %xmm1
    mulsd FL+32(%rsp), %xmm1
    movsd SLL(%rsp), %xmm2
    mulsd FRT+32(%rsp), %xmm2
    subsd %xmm2, %xmm1
    addsd %xmm0, %xmm1
    divsd %xmm9, %xmm1
    movsd %xmm1, OUT+32(%rsp)
    jmp .STORE

    /* ---------------- HLLC ---------------- */
.DOHLCC:
    movsd SLL(%rsp), %xmm0
    subsd VL+8(%rsp), %xmm0              /* N_L */
    movsd SRR(%rsp), %xmm1
    subsd VR+8(%rsp), %xmm1              /* N_R */
    movsd VR(%rsp), %xmm2
    mulsd %xmm1, %xmm2                   /* rho_R*N_R */
    movsd VL(%rsp), %xmm3
    mulsd %xmm0, %xmm3                   /* rho_L*N_L */
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4                   /* denom */
    movsd VR+8(%rsp), %xmm5
    mulsd %xmm2, %xmm5                   /* rho_R u_R N_R */
    movsd VL+8(%rsp), %xmm6
    mulsd %xmm3, %xmm6                   /* rho_L u_L N_L */
    subsd %xmm6, %xmm5
    addsd VL+32(%rsp), %xmm5
    subsd VR+32(%rsp), %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, QQ(%rsp)                /* q* */
    movsd SLL(%rsp), %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm6, DL(%rsp)                /* D_L */
    movsd SRR(%rsp), %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm6, DR(%rsp)                /* D_R */
    movsd VL(%rsp), %xmm7
    mulsd %xmm0, %xmm7
    divsd DL(%rsp), %xmm7
    movsd %xmm7, U1L(%rsp)               /* U*_L,1 */
    movsd VR(%rsp), %xmm7
    mulsd %xmm1, %xmm7
    divsd DR(%rsp), %xmm7
    movsd %xmm7, U1R(%rsp)               /* U*_R,1 */
    /* p* = rho_L N_L (q* - u_L) + p_L */
    movsd VL(%rsp), %xmm8
    mulsd %xmm0, %xmm8
    movsd QQ(%rsp), %xmm9
    subsd VL+8(%rsp), %xmm9
    mulsd %xmm9, %xmm8
    addsd VL+32(%rsp), %xmm8
    movsd %xmm8, PPS(%rsp)
    /* selection */
    movsd SLL(%rsp), %xmm0
    comisd LZERO(%rip), %xmm0
    jae .CPYL                            /* S_L >= 0 -> F_L */
    movsd QQ(%rsp), %xmm0
    comisd LZERO(%rip), %xmm0
    jae .STL                             /* q* >= 0 */
    movsd SRR(%rsp), %xmm0
    comisd LZERO(%rip), %xmm0
    jae .STR
    jmp .CPYR

.STL:
    movsd SLL(%rsp), %xmm1               /* S_L */
    movsd U1L(%rsp), %xmm2
    subsd VL(%rsp), %xmm2
    mulsd %xmm1, %xmm2
    addsd FL(%rsp), %xmm2
    movsd %xmm2, OUT(%rsp)
    movsd U1L(%rsp), %xmm2
    mulsd QQ(%rsp), %xmm2
    movsd VL(%rsp), %xmm3
    mulsd VL+8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd FL+8(%rsp), %xmm2
    movsd %xmm2, OUT+8(%rsp)
    movsd U1L(%rsp), %xmm2
    mulsd VL+16(%rsp), %xmm2
    movsd VL(%rsp), %xmm3
    mulsd VL+16(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd FL+16(%rsp), %xmm2
    movsd %xmm2, OUT+16(%rsp)
    movsd U1L(%rsp), %xmm2
    mulsd VL+24(%rsp), %xmm2
    movsd VL(%rsp), %xmm3
    mulsd VL+24(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd FL+24(%rsp), %xmm2
    movsd %xmm2, OUT+24(%rsp)
    movsd SLL(%rsp), %xmm2
    subsd VL+8(%rsp), %xmm2              /* N_L */
    mulsd ELL(%rsp), %xmm2
    movsd PPS(%rsp), %xmm3
    mulsd QQ(%rsp), %xmm3
    addsd %xmm3, %xmm2
    movsd VL+32(%rsp), %xmm3
    mulsd VL+8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    divsd DL(%rsp), %xmm2
    subsd ELL(%rsp), %xmm2
    mulsd %xmm1, %xmm2
    addsd FL+32(%rsp), %xmm2
    movsd %xmm2, OUT+32(%rsp)
    jmp .STORE

.STR:
    movsd SRR(%rsp), %xmm1               /* S_R */
    movsd U1R(%rsp), %xmm2
    subsd VR(%rsp), %xmm2
    mulsd %xmm1, %xmm2
    addsd FRT(%rsp), %xmm2
    movsd %xmm2, OUT(%rsp)
    movsd U1R(%rsp), %xmm2
    mulsd QQ(%rsp), %xmm2
    movsd VR(%rsp), %xmm3
    mulsd VR+8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd FRT+8(%rsp), %xmm2
    movsd %xmm2, OUT+8(%rsp)
    movsd U1R(%rsp), %xmm2
    mulsd VR+16(%rsp), %xmm2
    movsd VR(%rsp), %xmm3
    mulsd VR+16(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd FRT+16(%rsp), %xmm2
    movsd %xmm2, OUT+16(%rsp)
    movsd U1R(%rsp), %xmm2
    mulsd VR+24(%rsp), %xmm2
    movsd VR(%rsp), %xmm3
    mulsd VR+24(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd FRT+24(%rsp), %xmm2
    movsd %xmm2, OUT+24(%rsp)
    movsd SRR(%rsp), %xmm2
    subsd VR+8(%rsp), %xmm2              /* N_R */
    mulsd ERR(%rsp), %xmm2
    movsd PPS(%rsp), %xmm3
    mulsd QQ(%rsp), %xmm3
    addsd %xmm3, %xmm2
    movsd VR+32(%rsp), %xmm3
    mulsd VR+8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    divsd DR(%rsp), %xmm2
    subsd ERR(%rsp), %xmm2
    mulsd %xmm1, %xmm2
    addsd FRT+32(%rsp), %xmm2
    movsd %xmm2, OUT+32(%rsp)
    jmp .STORE

.CPYL:
    movsd FL(%rsp), %xmm2
    movsd %xmm2, OUT(%rsp)
    movsd FL+8(%rsp), %xmm2
    movsd %xmm2, OUT+8(%rsp)
    movsd FL+16(%rsp), %xmm2
    movsd %xmm2, OUT+16(%rsp)
    movsd FL+24(%rsp), %xmm2
    movsd %xmm2, OUT+24(%rsp)
    movsd FL+32(%rsp), %xmm2
    movsd %xmm2, OUT+32(%rsp)
    jmp .STORE

.CPYR:
    movsd FRT(%rsp), %xmm2
    movsd %xmm2, OUT(%rsp)
    movsd FRT+8(%rsp), %xmm2
    movsd %xmm2, OUT+8(%rsp)
    movsd FRT+16(%rsp), %xmm2
    movsd %xmm2, OUT+16(%rsp)
    movsd FRT+24(%rsp), %xmm2
    movsd %xmm2, OUT+24(%rsp)
    movsd FRT+32(%rsp), %xmm2
    movsd %xmm2, OUT+32(%rsp)
    jmp .STORE

    /* ---------------- degenerate fall-through --------------------------- */
.DEGEN:
    pxor %xmm0, %xmm0
    movsd %xmm0, OUT(%rsp)
    movsd %xmm0, OUT+8(%rsp)
    movsd %xmm0, OUT+16(%rsp)
    movsd %xmm0, OUT+24(%rsp)
    movsd %xmm0, OUT+32(%rsp)

    /* ---------------- artificial viscosity + output --------------------- */
.STORE:
    /* nu = C_v * max(u_A - u_B, 0)  (raw cells) */
    movsd 120(%rsi,%r10), %xmm0          /* u_{f-1} */
    subsd 176(%rsi,%r10), %xmm0          /* - u_f */
    maxsd LZERO(%rip), %xmm0
    mulsd ACV(%rsp), %xmm0
    /* mass */
    movsd 112(%rsi,%r10), %xmm1          /* rho_A */
    subsd 168(%rsi,%r10), %xmm1          /* - rho_B */
    mulsd %xmm0, %xmm1
    addsd OUT(%rsp), %xmm1
    movsd %xmm1, (%r8)
    /* x-momentum */
    movsd 112(%rsi,%r10), %xmm1
    mulsd 120(%rsi,%r10), %xmm1          /* rho_A u_A */
    movsd 168(%rsi,%r10), %xmm2
    mulsd 176(%rsi,%r10), %xmm2          /* rho_B u_B */
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd OUT+8(%rsp), %xmm1
    movsd %xmm1, 8(%r8)
    /* y-momentum */
    movsd OUT+16(%rsp), %xmm1
    movsd %xmm1, 16(%r8)
    /* z-momentum */
    movsd OUT+24(%rsp), %xmm1
    movsd %xmm1, 24(%r8)
    /* energy */
    movsd 120(%rsi,%r10), %xmm3
    mulsd %xmm3, %xmm3
    movsd 128(%rsi,%r10), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd 136(%rsi,%r10), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd 112(%rsi,%r10), %xmm3
    mulsd LHALF(%rip), %xmm3
    addsd 160(%rsi,%r10), %xmm3          /* E_A */
    movsd 176(%rsi,%r10), %xmm4
    mulsd %xmm4, %xmm4
    movsd 184(%rsi,%r10), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd 192(%rsi,%r10), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    mulsd 168(%rsi,%r10), %xmm4
    mulsd LHALF(%rip), %xmm4
    addsd 216(%rsi,%r10), %xmm4          /* E_B */
    subsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    addsd OUT+32(%rsp), %xmm3
    movsd %xmm3, 32(%r8)

    addq $56, %r10
    addq $40, %r8
    addq $8, %rdx
    decq %r9
    jnz .LOOP

    addq $FRAMESZ, %rsp
    ret

    .size ni_faceflux, . - ni_faceflux

    .section .note.GNU-stack,"",@progbits
