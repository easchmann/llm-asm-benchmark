/* ---------------------------------------------------------------------
 * spark_faceflux
 *
 * WENO5 reconstruction with pressure/velocity based flattening,
 * HLLC Riemann flux, optional hybrid (HLL) mode near flagged shocks,
 * and an artificial-viscosity correction.
 *
 * GNU as, AT&T syntax, System V AMD64 ABI.
 * Uses SSE2/AVX/AVX2 (no AVX-512), no external calls.
 *
 * Arguments: n = %rdi, q = %rsi, shock = %rdx, hybrid = %rcx,
 *            tiny = %xmm0, smalldens = %xmm1, smallpres = %xmm2,
 *            cvisc = %xmm3, flux = %r8
 *
 * Byte layout: cell i variable v   ->  byte 56*(i+4) + 8v of q.
 * With %rsi = base of cell f (var 0), cell (f+d) var 0 is at 56*d.
 * ------------------------------------------------------------------- */

    .section .rodata
    .p2align 5
THD:                                /* 1/3 */
    .double 0.33333333333333331, 0.33333333333333331
    .double 0.33333333333333331, 0.33333333333333331
M76:                                /* -7/6 */
    .double -1.1666666666666667, -1.1666666666666667
    .double -1.1666666666666667, -1.1666666666666667
E116:                               /* 11/6 */
    .double 1.8333333333333333, 1.8333333333333333
    .double 1.8333333333333333, 1.8333333333333333
M16:                                /* -1/6 */
    .double -0.16666666666666666, -0.16666666666666666
    .double -0.16666666666666666, -0.16666666666666666
E56:                                /* 5/6 */
    .double 0.83333333333333337, 0.83333333333333337
    .double 0.83333333333333337, 0.83333333333333337
H13:                                /* 13/12 */
    .double 1.0833333333333333, 1.0833333333333333
    .double 1.0833333333333333, 1.0833333333333333
QRTR:                               /* 1/4 */
    .double 0.25, 0.25, 0.25, 0.25
TWO:
    .double 2.0, 2.0, 2.0, 2.0
THREE:
    .double 3.0, 3.0, 3.0, 3.0
FOUR:
    .double 4.0, 4.0, 4.0, 4.0
E36:
    .double 1e-36, 1e-36, 1e-36, 1e-36
G1P:
    .double 0.1, 0.1, 0.1, 0.1
G2P:
    .double 0.6, 0.6, 0.6, 0.6
G3P:
    .double 0.3, 0.3, 0.3, 0.3
G1M:
    .double 0.3, 0.3, 0.3, 0.3
G2M:
    .double 0.6, 0.6, 0.6, 0.6
G3M:
    .double 0.1, 0.1, 0.1, 0.1
ONEQ:
    .double 1.0, 1.0, 1.0, 1.0
ZEROQ:
    .double 0.0, 0.0, 0.0, 0.0
ABST:                               /* absolute value mask, per lane (256b) */
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .p2align 4
ABSX:                               /* 128-bit absolute value mask */
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
ETA2:
    .double 1e-99
P085:
    .double 0.85
P075:
    .double 0.75
P025:
    .double 0.25
HALF:
    .double 0.5

    .text
/* ---------------- stack frame offsets ------------------------------ */
    .equ SVT,   0                /* saved tiny            */
    .equ SVD,   8                /* saved smalldens       */
    .equ SVP,   16               /* saved smallpres       */
    .equ SVC,   24               /* saved cvisc           */
    .equ FLS,   32               /* f at face f-1 blend   */
    .equ FRS,   40               /* f at face f   blend   */
    .equ FTD,   48               /* f-tilde for j=f-2..f+1 (4 doubles)   */
    .equ BUFL,  80               /* left cell:  q+(v0-3)@+0, q+(v4-6)@+32,
                                    q-(v0-3)@+64, q-(v4-6)@+96  (128 bytes) */
    .equ BUFR,  208              /* right cell: same layout             */
    .equ FRL,   336              /* F_L (5 doubles)       */
    .equ FRR,   384              /* F_R (5 doubles)       */
    .equ ELs,   432
    .equ ERs,   440
    .equ SLs,   448
    .equ SRs,   456
    .equ QSTs,  464              /* q star                */
    .equ NLs,   472              /* N_L                   */
    .equ NRs,   480              /* N_R                   */
    .equ RLs,   488              /* clamped rho_L         */
    .equ PLs,   496              /* clamped p_L           */
    .equ RRs,   504              /* clamped rho_R         */
    .equ PRs,   512              /* clamped p_R           */
    .equ FRB,   520              /* face flux (5 doubles) */
    .equ FRAME, 576

/* ---------------- flattening macro --------------------------------- */
/* AO = byte displacement of the *variable 0 of cell j* from %rsi,       */
/* i.e. AO = 56*(j - f).  Then within cell j (stride 56):                */
/*   rho_j @ AO, u_j @ AO+8, v_j @ AO+16, w_j @ AO+24,                   */
/*   p_j @ AO+32, gamma_j @ AO+40, eps_j @ AO+48.                        */
/* Neighbouring cells:                                                  */
/*   p_{j+1} @ AO+88      p_{j-1} @ AO-24                               */
/*   p_{j+2} @ AO+144     p_{j-2} @ AO-80                               */
/*   u_{j+1} @ AO+64      u_{j-1} @ AO-48                               */
/* DEST = stack slot for the resulting f-tilde.  Clobbers xmm0..xmm8.    */
    .macro FLATT AO, DEST
    vmovsd  (\AO+88)(%rsi), %xmm0          /* p_{j+1} */
    vsubsd  (\AO-24)(%rsi), %xmm0, %xmm0   /* - p_{j-1} */
    vandpd  ABSX(%rip), %xmm0, %xmm0
    vmovapd %xmm0, %xmm1                   /* Delta p_j */
    vmovsd  (\AO+144)(%rsi), %xmm2         /* p_{j+2} */
    vsubsd  (\AO-80)(%rsi), %xmm2, %xmm2   /* - p_{j-2} */
    vandpd  ABSX(%rip), %xmm2, %xmm2
    vmaxsd  ETA2(%rip), %xmm2, %xmm2
    vdivsd  %xmm2, %xmm0, %xmm0            /* b_j = Dp / max(eta, |Dp2|) */
    vmovsd  P085(%rip), %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3            /* 0.85 - b */
    vmovsd  P085(%rip), %xmm8
    vsubsd  P075(%rip), %xmm8, %xmm8       /* 0.85 - 0.75 */
    vdivsd  %xmm8, %xmm3, %xmm3
    vminsd  ONEQ(%rip), %xmm3, %xmm3
    vmaxsd  ZEROQ(%rip), %xmm3, %xmm3      /* a_j */
    vmovsd  (\AO+40)(%rsi), %xmm4          /* gamma_j */
    vmulsd  (\AO+32)(%rsi), %xmm4, %xmm4   /* gamma_j * p_j */
    vdivsd  %xmm4, %xmm1, %xmm5            /* Z_j */
    vmovsd  P075(%rip), %xmm6
    vsubsd  %xmm5, %xmm6, %xmm6            /* 0.75 - Z */
    vmovsd  P075(%rip), %xmm8
    vsubsd  P025(%rip), %xmm8, %xmm8       /* 0.75 - 0.25 */
    vdivsd  %xmm8, %xmm6, %xmm6
    vminsd  ONEQ(%rip), %xmm6, %xmm6
    vmaxsd  %xmm3, %xmm6, %xmm6            /* max(a_j, lim(Z_j)) */
    vmovsd  (\AO+64)(%rsi), %xmm7          /* u_{j+1} */
    vcomisd (\AO-48)(%rsi), %xmm7          /* vs u_{j-1} */
    jae 98f                                /* u_{j+1} >= u_{j-1}: f~ = 1 */
    vmovsd  %xmm6, (\DEST)(%rsp)
    jmp 99f
98:
    vmovsd  ONEQ(%rip), %xmm6
    vmovsd  %xmm6, (\DEST)(%rsp)
99:
    .endm

/* ---------------- WENO reconstruction macro ------------------------ */
/* BASE = displacement of the first component of cell C-2, variable v,  */
/* from %rsi.  BUF = stack slot of the cell buffer (q+ at +0, 4 lanes   */
/* covering variables v..v+3; q- at +64).  FBL = stack slot with f_C.   */
/* Clobbers ymm0..ymm15.                                                */
    .macro WENO BASE, BUF, FBL
    vmovupd (\BASE)(%rsi), %ymm0
    vmovupd (\BASE+56)(%rsi), %ymm1
    vmovupd (\BASE+112)(%rsi), %ymm2
    vmovupd (\BASE+168)(%rsi), %ymm3
    vmovupd (\BASE+224)(%rsi), %ymm4
    /* P1 -> ymm5 */
    vmulpd  THD(%rip), %ymm0, %ymm5
    vmulpd  M76(%rip), %ymm1, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vmulpd  E116(%rip), %ymm2, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    /* P2 -> ymm6 */
    vmulpd  M16(%rip), %ymm1, %ymm6
    vmulpd  E56(%rip), %ymm2, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmulpd  THD(%rip), %ymm3, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    /* P3 -> ymm7 */
    vmulpd  THD(%rip), %ymm2, %ymm7
    vmulpd  E56(%rip), %ymm3, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm7
    vmulpd  M16(%rip), %ymm4, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm7
    /* M1 -> ymm8 */
    vmulpd  M16(%rip), %ymm0, %ymm8
    vmulpd  E56(%rip), %ymm1, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm8
    vmulpd  THD(%rip), %ymm2, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm8
    /* M2 -> ymm9 */
    vmulpd  THD(%rip), %ymm1, %ymm9
    vmulpd  E56(%rip), %ymm2, %ymm10
    vaddpd  %ymm10, %ymm9, %ymm9
    vmulpd  M16(%rip), %ymm3, %ymm10
    vaddpd  %ymm10, %ymm9, %ymm9
    /* M3 -> ymm10 */
    vmulpd  E116(%rip), %ymm2, %ymm10
    vmulpd  M76(%rip), %ymm3, %ymm11
    vaddpd  %ymm11, %ymm10, %ymm10
    vmulpd  THD(%rip), %ymm4, %ymm11
    vaddpd  %ymm11, %ymm10, %ymm10
    /* beta1 -> ymm0 */
    vmulpd  TWO(%rip), %ymm1, %ymm11
    vsubpd  %ymm11, %ymm0, %ymm12
    vaddpd  %ymm2, %ymm12, %ymm12
    vmulpd  %ymm12, %ymm12, %ymm12
    vmulpd  FOUR(%rip), %ymm1, %ymm11
    vsubpd  %ymm11, %ymm0, %ymm13
    vmulpd  THREE(%rip), %ymm2, %ymm11
    vaddpd  %ymm11, %ymm13, %ymm13
    vmulpd  %ymm13, %ymm13, %ymm13
    vmulpd  QRTR(%rip), %ymm13, %ymm13
    vmulpd  H13(%rip), %ymm12, %ymm12
    vaddpd  %ymm13, %ymm12, %ymm0
    /* beta2 -> ymm1 */
    vmulpd  TWO(%rip), %ymm2, %ymm11
    vsubpd  %ymm11, %ymm1, %ymm12
    vaddpd  %ymm3, %ymm12, %ymm12
    vmulpd  %ymm12, %ymm12, %ymm12
    vsubpd  %ymm3, %ymm1, %ymm11
    vmulpd  %ymm11, %ymm11, %ymm11
    vmulpd  QRTR(%rip), %ymm11, %ymm11
    vmulpd  H13(%rip), %ymm12, %ymm12
    vaddpd  %ymm11, %ymm12, %ymm1
    /* beta3 -> ymm3 */
    vmulpd  TWO(%rip), %ymm3, %ymm11
    vsubpd  %ymm11, %ymm2, %ymm12
    vaddpd  %ymm4, %ymm12, %ymm12
    vmulpd  %ymm12, %ymm12, %ymm12
    vmulpd  THREE(%rip), %ymm2, %ymm11
    vmulpd  FOUR(%rip), %ymm3, %ymm13
    vsubpd  %ymm13, %ymm11, %ymm11
    vaddpd  %ymm4, %ymm11, %ymm11
    vmulpd  %ymm11, %ymm11, %ymm11
    vmulpd  QRTR(%rip), %ymm11, %ymm11
    vmulpd  H13(%rip), %ymm12, %ymm12
    vaddpd  %ymm11, %ymm12, %ymm3
    /* tau5 -> ymm4 (ymm2 = q_0 preserved) */
    vsubpd  %ymm3, %ymm0, %ymm4
    vandpd  ABST(%rip), %ymm4, %ymm4
    /* alpha+ and omega+ -> ymm11..13, combination -> ymm15 */
    vaddpd  E36(%rip), %ymm0, %ymm11
    vdivpd  %ymm11, %ymm4, %ymm11
    vaddpd  ONEQ(%rip), %ymm11, %ymm11
    vmulpd  G1P(%rip), %ymm11, %ymm11
    vaddpd  E36(%rip), %ymm1, %ymm12
    vdivpd  %ymm12, %ymm4, %ymm12
    vaddpd  ONEQ(%rip), %ymm12, %ymm12
    vmulpd  G2P(%rip), %ymm12, %ymm12
    vaddpd  E36(%rip), %ymm3, %ymm13
    vdivpd  %ymm13, %ymm4, %ymm13
    vaddpd  ONEQ(%rip), %ymm13, %ymm13
    vmulpd  G3P(%rip), %ymm13, %ymm13
    vaddpd  %ymm12, %ymm11, %ymm14
    vaddpd  %ymm13, %ymm14, %ymm14
    vdivpd  %ymm14, %ymm11, %ymm11
    vdivpd  %ymm14, %ymm12, %ymm12
    vdivpd  %ymm14, %ymm13, %ymm13
    vmulpd  %ymm5, %ymm11, %ymm15
    vmulpd  %ymm6, %ymm12, %ymm14
    vaddpd  %ymm14, %ymm15, %ymm15
    vmulpd  %ymm7, %ymm13, %ymm14
    vaddpd  %ymm14, %ymm15, %ymm15
    /* blend with f_C -> q+ (ymm15) */
    vbroadcastsd (\FBL)(%rsp), %ymm5
    vmovupd ONEQ(%rip), %ymm6
    vsubpd  %ymm5, %ymm6, %ymm6            /* 1 - f */
    vmulpd  %ymm5, %ymm15, %ymm15
    vmulpd  %ymm6, %ymm2, %ymm7
    vaddpd  %ymm7, %ymm15, %ymm15
    /* alpha- and omega- -> ymm11..13, combination -> ymm14 */
    vaddpd  E36(%rip), %ymm0, %ymm11
    vdivpd  %ymm11, %ymm4, %ymm11
    vaddpd  ONEQ(%rip), %ymm11, %ymm11
    vmulpd  G1M(%rip), %ymm11, %ymm11
    vaddpd  E36(%rip), %ymm1, %ymm12
    vdivpd  %ymm12, %ymm4, %ymm12
    vaddpd  ONEQ(%rip), %ymm12, %ymm12
    vmulpd  G2M(%rip), %ymm12, %ymm12
    vaddpd  E36(%rip), %ymm3, %ymm13
    vdivpd  %ymm13, %ymm4, %ymm13
    vaddpd  ONEQ(%rip), %ymm13, %ymm13
    vmulpd  G3M(%rip), %ymm13, %ymm13
    vaddpd  %ymm12, %ymm11, %ymm14
    vaddpd  %ymm13, %ymm14, %ymm14
    vdivpd  %ymm14, %ymm11, %ymm11
    vdivpd  %ymm14, %ymm12, %ymm12
    vdivpd  %ymm14, %ymm13, %ymm13
    vmulpd  %ymm8, %ymm11, %ymm14
    vmulpd  %ymm9, %ymm12, %ymm7
    vaddpd  %ymm7, %ymm14, %ymm14
    vmulpd  %ymm10, %ymm13, %ymm7
    vaddpd  %ymm7, %ymm14, %ymm14
    /* blend with f_C -> q- (ymm14) */
    vmulpd  %ymm5, %ymm14, %ymm14
    vmulpd  %ymm6, %ymm2, %ymm7
    vaddpd  %ymm7, %ymm14, %ymm14
    /* limiter: if (q+ - q0)(q0 - q-) <= 0 then both become q0 */
    vsubpd  %ymm2, %ymm15, %ymm0           /* q+ - q0 */
    vsubpd  %ymm14, %ymm2, %ymm1           /* q0 - q- */
    vmulpd  %ymm1, %ymm0, %ymm0
    vcmppd  $2, ZEROQ(%rip), %ymm0, %ymm0  /* <= 0 per lane */
    vblendvpd %ymm0, %ymm2, %ymm15, %ymm15
    vblendvpd %ymm0, %ymm2, %ymm14, %ymm14
    vmovupd %ymm15, (\BUF)(%rsp)
    vmovupd %ymm14, (\BUF+64)(%rsp)
    .endm

    .globl spark_faceflux
    .type  spark_faceflux, @function
    .p2align 4
spark_faceflux:
    push  %rbx
    push  %rbp
    push  %r12
    push  %r13
    push  %r14
    push  %r15
    sub   $FRAME, %rsp

    mov   %rsi, %rbx          /* q */
    mov   %rdx, %r12          /* shock */
    mov   %rcx, %r13          /* hybrid */
    mov   %rdi, %r15          /* n */
    mov   %r8,  %rbp          /* flux */
    vmovsd %xmm0, SVT(%rsp)
    vmovsd %xmm1, SVD(%rsp)
    vmovsd %xmm2, SVP(%rsp)
    vmovsd %xmm3, SVC(%rsp)
    xor   %r14d, %r14d        /* f = 0 */
    mov   %r8,  %r10          /* flux cursor */

.Lloop:
    cmp   %r15, %r14
    jg    .Ldone
    /* rsi = address of cell f, variable 0 */
    mov   %r14, %rsi
    imul  $56, %rsi, %rsi
    add   %rbx, %rsi
    add   $224, %rsi
    /* H = shock[f] or shock[f+1] */
    mov   (%r12,%r14,8), %r11
    or    8(%r12,%r14,8), %r11

    /* -------- flattening: f-tilde for cells f-2 .. f+1 -------- */
    /* AO = 56*(j - f): j = f-2 -> -112, j = f-1 -> -56,
       j = f -> 0, j = f+1 -> +56 */
    FLATT -112, FTD
    FLATT -56,  FTD+8
    FLATT 0,    FTD+16
    FLATT 56,   FTD+24
    /* f(f-1) = min(f~(f-2), f~(f-1), f~(f)) ;
       f(f)   = min(f~(f-1), f~(f), f~(f+1)) */
    vmovsd (FTD)(%rsp), %xmm0
    vminsd (FTD+8)(%rsp), %xmm0, %xmm0
    vminsd (FTD+16)(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, FLS(%rsp)
    vmovsd (FTD+8)(%rsp), %xmm0
    vminsd (FTD+16)(%rsp), %xmm0, %xmm0
    vminsd (FTD+24)(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, FRS(%rsp)

    /* -------- reconstruction of cells f-1 and f, 7 variables -------- */
    /* WENO base for cell C, variable group starting at v:
       BASE = 56*((C-2) - f) + 8*v */
    WENO -168, BUFL,     FLS       /* left cell, variables 0-3 */
    WENO -136, BUFL+32,  FLS       /* left cell, variables 4-6 */
    WENO -112, BUFR,     FRS       /* right cell, variables 0-3 */
    WENO  -80, BUFR+32,  FRS       /* right cell, variables 4-6 */

    /* -------- face states: clamp rho and p -------- */
    vmovsd BUFL(%rsp), %xmm0            /* rho_L */
    vmaxsd SVD(%rsp), %xmm0, %xmm0
    vmovsd (BUFL+32)(%rsp), %xmm1       /* p_L */
    vmaxsd SVP(%rsp), %xmm1, %xmm1
    vmovsd (BUFR+64)(%rsp), %xmm2       /* rho_R */
    vmaxsd SVD(%rsp), %xmm2, %xmm2
    vmovsd (BUFR+96)(%rsp), %xmm3       /* p_R */
    vmaxsd SVP(%rsp), %xmm3, %xmm3
    vmovsd %xmm0, RLs(%rsp)
    vmovsd %xmm1, PLs(%rsp)
    vmovsd %xmm2, RRs(%rsp)
    vmovsd %xmm3, PRs(%rsp)

    /* -------- degenerate state check against tiny -------- */
    vcomisd SVT(%rsp), %xmm0
    jb    .Lzero
    vcomisd SVT(%rsp), %xmm1
    jb    .Lzero
    vcomisd SVT(%_rsp-rel), %xmm2
.Lzero_check_cont:
    jb    .Lzero
    vcomisd SVT(%rsp), %xmm3
    jb    .Lzero

    /* -------- sound speeds -------- */
    vmovsd (BUFL+40)(%rsp), %xmm5       /* gamma_L */
    vmulsd %xmm1, %xmm5, %xmm5
    vdivsd %xmm0, %xmm5, %xmm5
    vsqrtsd %xmm5, %xmm5, %xmm5         /* c_L */
    vmovsd (BUFR+104)(%rsp), %xmm6      /* gamma_R */
    vmulsd %xmm3, %xmm6, %xmm6
    vdivsd %xmm2, %xmm6, %xmm6
    vsqrtsd %xmm6, %xmm6, %xmm6         /* c_R */
    vmovsd (BUFL+8)(%rsp), %xmm7        /* u_L */
    vmovsd (BUFR+72)(%rsp), %xmm8       /* u_R */
    vsubsd %xmm5, %xmm7, %xmm9          /* u_L - c_L */
    vsubsd %xmm6, %xmm8, %xmm10         /* u_R - c_R */
    vminsd %xmm10, %xmm9, %xmm9         /* S_L */
    vmovsd %xmm9, SLs(%rsp)
    vaddsd %xmm5, %xmm7, %xmm10         /* u_L + c_L */
    vaddsd %xmm6, %xmm8, %xmm11         /* u_R + c_R */
    vmaxsd %xmm11, %xmm10, %xmm10       /* S_R */
    vmovsd %xmm10, SRs(%rsp)

    /* -------- energies -------- */
    vmulsd %xmm7, %xmm7, %xmm11
    vmovsd (BUFL+16)(%rsp), %xmm12
    vmulsd %xmm12, %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    vmovsd (BUFL+24)(%rsp), %xmm12
    vmulsd %xmm12, %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    vmulsd %xmm0, %xmm11, %xmm11
    vmulsd HALF(%rip), %xmm11, %xmm11
    vaddsd (BUFL+48)(%rsp), %xmm11, %xmm11  /* E_L */
    vmovsd %xmm11, ELs(%rsp)
    vmulsd %xmm8, %xmm8, %xmm12
    vmovsd (BUFR+80)(%rsp), %xmm13
    vmulsd %xmm13, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmovsd (BUFR+88)(%rsp), %xmm13
    vmulsd %xmm13, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmulsd %xmm2, %xmm12, %xmm12
    vmulsd HALF(%rip), %xmm12, %xmm12
    vaddsd (BUFR+112)(%rsp), %xmm12, %xmm12 /* E_R */
    vmovsd %xmm12, ERs(%rsp)

    /* -------- physical fluxes F_L and F_R -------- */
    vmulsd %xmm0, %xmm7, %xmm13         /* rho_L u_L */
    vmovsd %xmm13, FRL(%rsp)
    vmulsd %xmm7, %xmm13, %xmm14
    vaddsd %xmm1, %xmm14, %xmm14
    vmovsd %xmm14, (FRL+8)(%rsp)
    vmovsd (BUFL+16)(%rsp), %xmm15
    vmulsd %xmm13, %xmm15, %xmm14
    vmovsd %xmm14, (FRL+16)(%rsp)
    vmovsd (BUFL+24)(%rsp), %xmm15
    vmulsd %xmm13, %xmm15, %xmm14
    vmovsd %xmm14, (FRL+24)(%rsp)
    vaddsd %xmm1, %xmm11, %xmm14        /* E_L + p_L */
    vmulsd %xmm7, %xmm14, %xmm14
    vmovsd %xmm14, (FRL+32)(%rsp)

    vmulsd %xmm2, %xmm8, %xmm13         /* rho_R u_R */
    vmovsd %xmm13, FRR(%rsp)
    vmulsd %xmm8, %xmm13, %xmm14
    vaddsd %xmm3, %xmm14, %xmm14
    vmovsd %xmm14, (FRR+8)(%rsp)
    vmovsd (BUFR+80)(%rsp), %xmm15
    vmulsd %xmm13, %xmm15, %xmm14
    vmovsd %xmm14, (FRR+16)(%rsp)
    vmovsd (BUFR+88)(%rsp), %xmm15
    vmulsd %xmm13, %xmm15, %xmm14
    vmovsd %xmm14, (FRR+24)(%rsp)
    vaddsd %xmm3, %xmm12, %xmm14        /* E_R + p_R */
    vmulsd %xmm8, %xmm14, %xmm14
    vmovsd %xmm14, (FRR+32)(%rsp)

    /* -------- N_L, N_R -------- */
    vmovsd SLs(%rsp), %xmm9
    vsubsd %xmm7, %xmm9, %xmm9          /* S_L - u_L */
    vmovsd %xmm9, NLs(%rsp)
    vmovsd SRs(%rsp), %xmm10
    vsubsd %xmm8, %xmm10, %xmm10        /* S_R - u_R */
    vmovsd %xmm10, NRs(%rsp)

    /* -------- q* -------- */
    vmulsd %xmm2, %xmm10, %xmm11        /* rho_R N_R */
    vmulsd %xmm0, %xmm9, %xmm12         /* rho_L N_L */
    vsubsd %xmm12, %xmm11, %xmm11       /* denominator */
    vmulsd %xmm8, %xmm2, %xmm12         /* rho_R u_R */
    vmulsd %xmm10, %xmm12, %xmm12       /* rho_R u_R N_R */
    vmulsd %xmm7, %xmm0, %xmm13         /* rho_L u_L */
    vmulsd %xmm9, %xmm13, %xmm13        /* rho_L u_L N_L */
    vsubsd %xmm13, %xmm12, %xmm12
    vaddsd %xmm1, %xmm12, %xmm12
    vsubsd %xmm3, %xmm12, %xmm12
    vdivsd %xmm11, %xmm12, %xmm12       /* q* */
    vmovsd %xmm12, QSTs(%rsp)

    /* -------- HLLC selection -------- */
    vmovsd SLs(%rsp), %xmm15
    vcomisd ZEROQ(%rip), %xmm15
    jae   .LBFL                         /* S_L >= 0: F_L */
    vcomisd ZEROQ(%rip), %xmm12
    jae   .LBLST                        /* S_L < 0, q* >= 0: left star */
    vmovsd SRs(%rsp), %xmm15
    vcomisd ZEROQ(%rip), %xmm15
    jae   .LBRST                        /* S_R >= 0: right star */
    jmp   .LBFRR                        /* otherwise: F_R */

.LBFL:
    vmovups FRL(%rsp), %xmm0
    vmovups %xmm0, FRB(%rsp)
    vmovups (FRL+16)(%rsp), %xmm0
    vmovups %xmm0, (FRB+16)(%rsp)
    vmovsd (FRL+32)(%rsp), %xmm0
    vmovsd %xmm0, (FRB+32)(%rsp)
    jmp   .Lhy

.LBFRR:
    vmovups FRR(%rsp), %xmm0
    vmovups %xmm0, FRB(%rsp)
    vmovups (FRR+16)(%rsp), %xmm0
    vmovups %xmm0, (FRB+16)(%rsp)
    vmovsd (FRR+32)(%rsp), %xmm0
    vmovsd %xmm0, (FRB+32)(%rsp)
    jmp   .Lhy

/* --- S_L < 0, q* >= 0 : F = F_L + S_L (U*_L - U_L) --- */
.LBLST:
    vmovsd SLs(%rsp), %xmm0             /* S_L */
    vmovsd QSTs(%rsp), %xmm1            /* q* */
    vsubsd %xmm1, %xmm0, %xmm2          /* D_L = S_L - q* */
    vmovsd NLs(%rsp), %xmm3             /* N_L */
    vmovsd RLs(%rsp), %xmm9             /* rho_L */
    vmulsd %xmm3, %xmm9, %xmm4
    vdivsd %xmm2, %xmm4, %xmm4          /* rho_L N_L / D_L */
    vmulsd %xmm1, %xmm4, %xmm5          /* * q* */
    vmulsd (BUFL+16)(%rsp), %xmm9, %xmm6
    vmulsd %xmm3, %xmm6, %xmm6
    vdivsd %xmm2, %xmm6, %xmm6
    vmulsd (BUFL+24)(%rsp), %xmm9, %xmm7
    vmulsd %xmm3, %xmm7, %xmm7
    vdivsd %xmm2, %xmm7, %xmm7
    vmovsd (BUFL+8)(%rsp), %xmm8        /* u_L */
    vsubsd %xmm8, %xmm1, %xmm10         /* q* - u_L */
    vmulsd %xmm3, %xmm9, %xmm11
    vmulsd %xmm10, %xmm11, %xmm11
    vaddsd PLs(%rsp), %xmm11, %xmm11    /* p* */
    vmulsd ELs(%rsp), %xmm3, %xmm12
    vmulsd %xmm1, %xmm11, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmulsd PLs(%rsp), %xmm8, %xmm13
    vsubsd %xmm13, %xmm12, %xmm12
    vdivsd %xmm2, %xmm12, %xmm12        /* U*_L energy component */
    /* assemble F */
    vmovsd RLs(%rsp), %xmm9
    vsubsd %xmm9, %xmm4, %xmm14
    vmulsd %xmm0, %xmm14, %xmm14
    vaddsd FRL(%rsp), %xmm14, %xmm14
    vmovsd %xmm14, FRB(%rsp)
    vmulsd (BUFL+8)(%rsp), %xmm9, %xmm9 /* rho_L u_L */
    vsubsd %xmm9, %xmm5, %xmm14
    vmulsd %xmm0, %xmm14, %xmm14
    vaddsd (FRL+8)(%rsp), %xmm14, %xmm14
    vmovsd %xmm14, (FRB+8)(%rsp)
    vmovsd RLs(%rsp), %xmm9
    vmulsd (BUFL+16)(%rsp), %xmm9, %xmm9
    vsubsd %xmm9, %xmm6, %xmm14
    vmulsd %xmm0, %xmm14, %xmm14
    vaddsd (FRL+16)(%rsp), %xmm14, %xmm14
    vmovsd %xmm14, (FRB+16)(%rsp)
    vmovsd RLs(%rsp), %xmm9
    vmulsd (BUFL+24)(%rsp), %xmm9, %xmm9
    vsubsd %xmm9, %xmm7, %xmm14
    vmulsd %xmm0, %xmm14, %xmm14
    vaddsd (FRL+24)(%rsp), %xmm14, %xmm14
    vmovsd %xmm14, (FRB+24)(%rsp)
    vsubsd ELs(%rsp), %xmm12, %xmm12
    vmulsd %xmm0, %xmm12, %xmm12
    vaddsd (FRL+32)(%rsp), %xmm12, %xmm12
    vmovsd %xmm12, (FRB+32)(%rsp)
    jmp   .Lhy

/* --- S_L < 0, q* < 0, S_R >= 0 : F = F_R + S_R (U*_R - U_R) --- */
.LBRST:
    vmovsd QSTs(%rsp), %xmm1            /* q* */
    vmovsd SRs(%rsp), %xmm0             /* S_R */
    vsubsd %xmm1, %xmm0, %xmm2          /* D_R = S_R - q* */
    vmovsd (BUFL+8)(%rsp), %xmm8        /* u_L */
    vmovsd RLs(%rsp), %xmm9
    vmulsd NLs(%rsp), %xmm9, %xmm9      /* rho_L N_L */
    vsubsd %xmm8, %xmm1, %xmm10         /* q* - u_L */
    vmulsd %xmm10, %xmm9, %xmm9
    vaddsd PLs(%rsp), %xmm9, %xmm9      /* p* */
    vmovsd NRs(%rsp), %xmm3             /* N_R */
    vmovsd RRs(%rsp), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vdivsd %xmm2, %xmm4, %xmm4          /* rho_R N_R / D_R */
    vmulsd %xmm1, %xmm4, %xmm5          /* * q* */
    vmovsd RRs(%rsp), %xmm6
    vmulsd (BUFR+80)(%rsp), %xmm6, %xmm6
    vmulsd %xmm3, %xmm6, %xmm6
    vdivsd %xmm2, %xmm6, %xmm6
    vmovsd RRs(%rsp), %xmm7
    vmulsd (BUFR+88)(%rsp), %xmm7, %xmm7
    vmulsd %xmm3, %xmm7, %xmm7
    vdivsd %xmm2, %xmm7, %xmm7
    vmulsd ERs(%rsp), %xmm3, %xmm10
    vmulsd %xmm1, %xmm9, %xmm11         /* p* q* */
    vaddsd %xmm11, %xmm10, %xmm10
    vmovsd (BUFR+72)(%rsp), %xmm15
    vmulsd PRs(%rsp), %xmm15, %xmm11    /* p_R u_R */
    vsubsd %xmm11, %xmm10, %xmm10
    vdivsd %xmm2, %xmm10, %xmm10        /* U*_R energy component */
    /* assemble F */
    vmovsd RRs(%rsp), %xmm9
    vsubsd %xmm9, %xmm4, %xmm14
    vmulsd %xmm0, %xmm14, %xmm14
    vaddsd FRR(%rsp), %xmm14, %xmm14
    vmovsd %xmm14, FRB(%rsp)
    vmulsd (BUFR+72)(%rsp), %xmm9, %xmm9
    vsubsd %xmm9, %xmm5, %xmm14
    vmulsd %xmm0, %xmm14, %xmm14
    vaddsd (FRR+8)(%rsp), %xmm14, %xmm14
    vmovsd %xmm14, (FRB+8)(%rsp)
    vmovsd RRs(%rsp), %xmm9
    vmulsd (BUFR+80)(%rsp), %xmm9, %xmm9
    vsubsd %xmm9, %xmm6, %xmm14
    vmulsd %xmm0, %xmm14, %xmm14
    vaddsd (FRR+16)(%rsp), %xmm14, %xmm14
    vmovsd %xmm14, (FRB+16)(%rsp)
    vmovsd RRs(%rsp), %xmm9
    vmulsd (BUFR+88)(%rsp), %xmm9, %xmm9
    vsubsd %xmm9, %xmm7, %xmm14
    vmulsd %xmm0, %xmm14, %xmm14
    vaddsd (FRR+24)(%rsp), %xmm14, %xmm14
    vmovsd %xmm14, (FRB+24)(%rsp)
    vsubsd ERs(%rsp), %xmm10, %xmm12
    vmulsd %xmm0, %xmm12, %xmm12
    vaddsd (FRR+32)(%rsp), %xmm12, %xmm12
    vmovsd %xmm12, (FRB+32)(%rsp)
    jmp   .Lhy

/* -------- hybrid (HLL) override near flagged shocks -------- */
.Lhy:
    test  %r13, %r13
    jz    .Lvisc
    test  %r11, %r11
    jz    .Lvisc
    vmovsd SLs(%rsp), %xmm15
    vcomisd ZEROQ(%rip), %xmm15
    ja    .LHFL                         /* S_L > 0: F_L */
    vmovsd SRs(%rsp), %xmm15
    vcomisd ZEROQ(%rip), %xmm15
    jb    .LHFRR                        /* S_L <= 0 and S_R < 0: F_R */
    /* F = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    vmovsd SRs(%rsp), %xmm14
    vmovsd SLs(%rsp), %xmm15
    vsubsd %xmm15, %xmm14, %xmm12       /* S_R - S_L */
    vmulsd %xmm15, %xmm14, %xmm13       /* S_R S_L */
    /* component 0 */
    vmovsd RRs(%rsp), %xmm0
    vsubsd RLs(%rsp), %xmm0, %xmm0
    vmulsd %xmm13, %xmm0, %xmm0
    vmulsd FRL(%rsp), %xmm14, %xmm1
    vmulsd FRR(%rsp), %xmm15, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vdivsd %xmm12, %xmm0, %xmm0
    vmovsd %xmm0, FRB(%rsp)
    /* component 1 */
    vmovsd RRs(%rsp), %xmm3
    vmulsd (BUFR+72)(%rsp), %xmm3, %xmm3
    vmovsd RLs(%rsp), %xmm4
    vmulsd (BUFL+8)(%rsp), %xmm4, %xmm4
    vsubsd %xmm4, %xmm3, %xmm3
    vmulsd %xmm13, %xmm3, %xmm3
    vmulsd (FRL+8)(%rsp), %xmm14, %xmm1
    vmulsd (FRR+8)(%rsp), %xmm15, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    vdivsd %xmm12, %xmm3, %xmm3
    vmovsd %xmm3, (FRB+8)(%rsp)
    /* component 2 */
    vmovsd RRs(%rsp), %xmm3
    vmulsd (BUFR+80)(%rsp), %xmm3, %xmm3
    vmovsd RLs(%rsp), %xmm4
    vmulsd (BUFL+16)(%rsp), %xmm4, %xmm4
    vsubsd %xmm4, %xmm3, %xmm3
    vmulsd %xmm13, %xmm3, %xmm3
    vmulsd (FRL+16)(%rsp), %xmm14, %xmm1
    vmulsd (FRR+16)(%rsp), %xmm15, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    vdivsd %xmm12, %xmm3, %xmm3
    vmovsd %xmm3, (FRB+16)(%rsp)
    /* component 3 */
    vmovsd RRs(%rsp), %xmm3
    vmulsd (BUFR+88)(%rsp), %xmm3, %xmm3
    vmovsd RLs(%rsp), %xmm4
    vmulsd (BUFL+24)(%rsp), %xmm4, %xmm4
    vsubsd %xmm4, %xmm3, %xmm3
    vmulsd %xmm13, %xmm3, %xmm3
    vmulsd (FRL+24)(%rsp), %xmm14, %xmm1
    vmulsd (FRR+24)(%rsp), %xmm15, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    vdivsd %xmm12, %xmm3, %xmm3
    vmovsd %xmm3, (FRB+24)(%rsp)
    /* component 4 */
    vmovsd ERs(%rsp), %xmm3
    vsubsd ELs(%rsp), %xmm3, %xmm3
    vmulsd %xmm13, %xmm3, %xmm3
    vmulsd (FRL+32)(%rsp), %xmm14, %xmm1
    vmulsd (FRR+32)(%rsp), %xmm15, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    vdivsd %xmm12, %xmm3, %xmm3
    vmovsd %xmm3, (FRB+32)(%rsp)
    jmp   .Lvisc

.LHFL:
    vmovups FRL(%rsp), %xmm0
    vmovups %xmm0, FRB(%rsp)
    vmovups (FRL+16)(%rsp), %xmm0
    vmovups %xmm0, (FRB+16)(%rsp)
    vmovsd (FRL+32)(%rsp), %xmm0
    vmovsd %xmm0, (FRB+32)(%rsp)
    jmp   .Lvisc

.LHFRR:
    vmovups FRR(%rsp), %xmm0
    vmovups %xmm0, FRB(%rsp)
    vmovups (FRR+16)(%rsp), %xmm0
    vmovups %xmm0, (FRB+16)(%rsp)
    vmovsd (FRR+32)(%rsp), %xmm0
    vmovsd %xmm0, (FRB+32)(%rsp)
    jmp   .Lvisc

/* -------- zero Riemann flux for degenerate states -------- */
.Lzero:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, FRB(%rsp)
    vmovsd %xmm0, (FRB+8)(%rsp)
    vmovsd %xmm0, (FRB+16)(%rsp)
    vmovsd %xmm0, (FRB+24)(%rsp)
    vmovsd %xmm0, (FRB+32)(%rsp)

/* -------- artificial viscosity from cells f-1 and f -------- */
.Lvisc:
    vmovsd -48(%rsi), %xmm1             /* u_A */
    vsubsd 8(%rsi), %xmm1, %xmm1        /* u_A - u_B */
    vmaxsd ZEROQ(%rip), %xmm1, %xmm1
    vmulsd SVC(%rsp), %xmm1, %xmm1      /* nu */
    /* mass */
    vmovsd -56(%rsi), %xmm2
    vsubsd 0(%rsi), %xmm2, %xmm2        /* rho_A - rho_B */
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd FRB(%rsp), %xmm2, %xmm2
    vmovsd %xmm2, FRB(%rsp)
    /* x-momentum */
    vmovsd -56(%rsi), %xmm2
    vmulsd -48(%rsi), %xmm2, %xmm2      /* rho_A u_A */
    vmovsd 0(%rsi), %xmm3
    vmulsd 8(%rsi), %xmm3, %xmm3        /* rho_B u_B */
    vsubsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (FRB+8)(%rsp), %xmm2, %xmm2
    vmovsd %xmm2, (FRB+8)(%rsp)
    /* y-momentum */
    vmovsd -56(%rsi), %xmm2
    vmulsd -40(%rsi), %xmm2, %xmm2
    vmovsd 0(%rsi), %xmm3
    vmulsd 16(%rsi), %xmm3, %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (FRB+16)(%rsp), %xmm2, %xmm2
    vmovsd %xmm2, (FRB+16)(%rsp)
    /* z-momentum */
    vmovsd -56(%rsi), %xmm2
    vmulsd -32(%rsi), %xmm2, %xmm2
    vmovsd 0(%rsi), %xmm3
    vmulsd 24(%rsi), %xmm3, %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (FRB+24)(%rsp), %xmm2, %xmm2
    vmovsd %xmm2, (FRB+24)(%rsp)
    /* E^v_A */
    vmovsd -48(%rsi), %xmm2
    vmulsd %xmm2, %xmm2, %xmm2
    vmovsd -40(%rsi), %xmm3
    vmulsd %xmm3, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd -32(%rsi), %xmm3
    vmulsd %xmm3, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmulsd -56(%rsi), %xmm2, %xmm2
    vmulsd HALF(%rip), %xmm2, %xmm2
    vaddsd -8(%rsi), %xmm2, %xmm2
    /* E^v_B */
    vmovsd 8(%rsi), %xmm3
    vmulsd %xmm3, %xmm3, %xmm3
    vmovsd 16(%rsi), %xmm4
    vmulsd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd 24(%rsi), %xmm4
    vmulsd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmulsd 0(%rsi), %xmm3, %xmm3
    vmulsd HALF(%rip), %xmm3, %xmm3
    vaddsd 48(%rsi), %xmm3, %xmm3
    vsubsd %xmm3, %xmm2, %xmm4          /* E^v_A - E^v_B */
    vmulsd %xmm1, %xmm4, %xmm4
    vaddsd (FRB+32)(%rsp), %xmm4, %xmm4
    vmovsd %xmm4, (FRB+32)(%rsp)

    /* -------- store the flux at face f -------- */
    vmovups FRB(%rsp), %xmm0
    vmovups %xmm0, (%r10)
    vmovups (FRB+16)(%rsp), %xmm0
    vmovups %xmm0, 16(%r10)
    vmovsd (FRB+32)(%rsp), %xmm0
    vmovsd %xmm0, 32(%r10)

    add   $40, %r10
    inc   %r14
    jmp   .Lloop

.Ldone:
    vzeroupper
    add   $FRAME, %rsp
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbp
    pop   %rbx
    ret

    .section .note.GNU-stack,"",@progbits
