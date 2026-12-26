/*  spark_weno — WENO5 finite-volume reconstruction (q+/q-) for a 7-variable primitive
 *  state vector.
 *
 *  System V AMD64, GNU assembler (AT&T syntax), AVX/AVX2 only (no AVX-512).
 *
 *  Calling convention:
 *      %rdi   = n
 *      %rsi   = q        (primitive state, 7 doubles per cell, cells -2..n+1)
 *      %rdx   = flat     (n doubles)
 *      %xmm0  = smalldens
 *      %xmm1  = smallpres
 *      %rcx   = qm       (7 doubles per cell output, left face)
 *      %r8    = qp       (7 doubles per cell output, right face)
 *
 *  Strategy: the pointwise WENO math is completely lane-independent, so each
 *  cell is processed with the 7 variables split into two vector groups:
 *  variables 0..3 in a full YMM group and variables 4..6 in a second group
 *  (only 3 valid lanes).  The floating point operation order of the scalar
 *  C reference is reproduced exactly (no FMA contraction), so results are
 *  bit-identical to a scalar IEEE build of the reference loop.
 */

        .text
        .globl  spark_weno
        .type   spark_weno, @function

/* ------------------------------------------------------------------ */
/*  Register map inside the vector kernel (per group of variables):   */
/*      ymm0..ymm4 : s0 .. s4   (5-point stencil, one lane per variable) */
/*      ymm5       : t / scratch / final um */
/*      ymm6       : u / scratch */
/*      ymm7..ymm9 : b1, b2, b3 (smoothness indicators)               */
/*      ymm10      : f (flatness, broadcast)          — loop persistent */
/*      ymm11      : 1.0                              — loop persistent */
/*      ymm12      : up */
/*      ymm13,y14  : weight / partial products                        */
/*      ymm15      : scratch                                          */
/* ------------------------------------------------------------------ */

/*  WENO4 OFF, FULL
 *      OFF : byte displacement of variable group within cell (0 or 32)
 *      FULL: 1 = four valid lanes  (variables 0..3)
 *            0 = three valid lanes (variables 4..6); lane 3 is garbage
 *                and is never stored.  For the s4 load in the 3-lane case
 *                the raw load is shifted one lane left so that the 32-byte
 *                read stays inside the q array even for the last cell.
 */
.macro WENO4 OFF, FULL

        /* ---- load stencil: s_k = Q(i-2+k, v) = q[7i + 7k + v] ---- */
        vmovupd    (\OFF)(%r11), %ymm0
        vmovupd    (\OFF)+56(%r11), %ymm1
        vmovupd    (\OFF)+112(%r11), %ymm2
        vmovupd    (\OFF)+168(%r11), %ymm3
.if \FULL
        vmovupd    (\OFF)+224(%r11), %ymm4
.else
        /* load one lane early, rotate: lanes 0..2 become v4,v5,v6 */
        vmovupd    (\OFF)+248(%r11), %ymm4
        vpermpd    $0x39, %ymm4, %ymm4
.endif

        /* ---- b1:  t = s0 - 2*s1 + s2 ;  u = s0 - 4*s1 + 3*s2 ---- */
        vmulpd     .LC2(%rip), %ymm1, %ymm5
        vsubpd     %ymm5, %ymm0, %ymm5
        vaddpd     %ymm2, %ymm5, %ymm5
        vmulpd     .LC4(%rip), %ymm1, %ymm6
        vsubpd     %ymm6, %ymm0, %ymm6
        vmulpd     .LC3(%rip), %ymm2, %ymm15
        vaddpd     %ymm15, %ymm6, %ymm6
        vmulpd     %ymm5, %ymm5, %ymm7
        vmulpd     .LC1312(%rip), %ymm7, %ymm7
        vmulpd     %ymm6, %ymm6, %ymm6
        vmulpd     .LC025(%rip), %ymm6, %ymm6
        vaddpd     %ymm6, %ymm7, %ymm7            /* b1 */

        /* ---- b2:  t = s1 - 2*s2 + s3 ;  u = s1 - s3 ---- */
        vmulpd     .LC2(%rip), %ymm2, %ymm5
        vsubpd     %ymm5, %ymm1, %ymm5
        vaddpd     %ymm3, %ymm5, %ymm5
        vsubpd     %ymm3, %ymm1, %ymm6
        vmulpd     %ymm5, %ymm5, %ymm7
        vmulpd     .LC1312(%rip), %ymm7, %ymm7
        vmulpd     %ymm6, %ymm6, %ymm6
        vmulpd     .LC025(%rip), %ymm6, %ymm6
        vaddpd     %ymm6, %ymm7, %ymm8            /* b2 */

        /* ---- b3:  t = s2 - 2*s3 + s4 ;  u = 3*s2 - 4*s3 + s4 ---- */
        vmulpd     .LC2(%rip), %ymm3, %ymm5
        vsubpd     %ymm5, %ymm2, %ymm5
        vaddpd     %ymm4, %ymm5, %ymm5
        vmulpd     .LC3(%rip), %ymm2, %ymm6
        vmulpd     .LC4(%rip), %ymm3, %ymm15
        vsubpd     %ymm15, %ymm6, %ymm6
        vaddpd     %ymm4, %ymm6, %ymm6
        vmulpd     %ymm5, %ymm5, %ymm7
        vmulpd     .LC1312(%rip), %ymm7, %ymm7
        vmulpd     %ymm6, %ymm6, %ymm6
        vmulpd     .LC025(%rip), %ymm6, %ymm6
        vaddpd     %ymm6, %ymm7, %ymm9            /* b3 */

        /* ---- tau = |b1 - b3| ---- */
        vsubpd     %ymm9, %ymm7, %ymm5
        vandpd     .LCABS(%rip), %ymm5, %ymm5

        /* ---- b_k = 1 + tau/(b_k + 1e-36) ---- */
        vaddpd     .LCEPS(%rip), %ymm7, %ymm6
        vdivpd     %ymm6, %ymm5, %ymm7
        vaddpd     .LCONE(%rip), %ymm7, %ymm7
        vaddpd     .LCEPS(%rip), %ymm8, %ymm6
        vdivpd     %ymm6, %ymm5, %ymm8
        vaddpd     .LCONE(%rip), %ymm8, %ymm8
        vaddpd     .LCEPS(%rip), %ymm9, %ymm6
        vdivpd     %ymm6, %ymm5, %ymm9
        vaddpd     .LCONE(%rip), %ymm9, %ymm9

        /* ================= up ================= */
        vmulpd     .LC01(%rip), %ymm7, %ymm5      /* a1 = 0.1*b1 */
        vmulpd     .LC06(%rip), %ymm8, %ymm6      /* a2 = 0.6*b2 */
        vaddpd     %ymm6, %ymm5, %ymm5
        vmulpd     .LC03(%rip), %ymm9, %ymm6      /* a3 = 0.3*b3 */
        vaddpd     %ymm6, %ymm5, %ymm5
        vdivpd     %ymm5, %ymm11, %ymm5           /* inv = 1/(sum) */

        vmulpd     .LC01(%rip), %ymm7, %ymm13     /* a1 */
        vmulpd     %ymm13, %ymm5, %ymm13          /* inv*a1 */
        vmulpd     .LCT26(%rip), %ymm0, %ymm15
        vmulpd     .LCM76(%rip), %ymm1, %ymm14
        vaddpd     %ymm14, %ymm15, %ymm15
        vmulpd     .LCP116(%rip), %ymm2, %ymm14
        vaddpd     %ymm14, %ymm15, %ymm15
        vmulpd     %ymm15, %ymm13, %ymm13         /* T1 */
        vmulpd     .LC06(%rip), %ymm8, %ymm14     /* a2 */
        vmulpd     %ymm14, %ymm5, %ymm14          /* inv*a2 */
        vmulpd     .LCM16(%rip), %ymm1, %ymm15
        vmulpd     .LCP56(%rip), %ymm2, %ymm6
        vaddpd     %ymm6, %ymm15, %ymm15
        vmulpd     .LCT26(%rip), %ymm3, %ymm6
        vaddpd     %ymm6, %ymm15, %ymm15
        vmulpd     %ymm15, %ymm14, %ymm14         /* T2 */
        vaddpd     %ymm14, %ymm13, %ymm13
        vmulpd     .LC03(%rip), %ymm9, %ymm14     /* a3 */
        vmulpd     %ymm14, %ymm5, %ymm14          /* inv*a3 */
        vmulpd     .LCT26(%rip), %ymm2, %ymm15
        vmulpd     .LCP56(%rip), %ymm3, %ymm6
        vaddpd     %ymm6, %ymm15, %ymm15
        vmulpd     .LCM16(%rip), %ymm4, %ymm6
        vaddpd     %ymm6, %ymm15, %ymm15
        vmulpd     %ymm15, %ymm14, %ymm14         /* T3 */
        vaddpd     %ymm14, %ymm13, %ymm12         /* up */

        /* ================= um ================= */
        vmulpd     .LC03(%rip), %ymm7, %ymm5      /* a1 = 0.3*b1 */
        vmulpd     .LC06(%rip), %ymm8, %ymm6      /* a2 = 0.6*b2 */
        vaddpd     %ymm6, %ymm5, %ymm5
        vmulpd     .LC01(%rip), %ymm9, %ymm6      /* a3 = 0.1*b3 */
        vaddpd     %ymm6, %ymm5, %ymm5
        vdivpd     %ymm5, %ymm11, %ymm5           /* inv */

        vmulpd     .LC03(%rip), %ymm7, %ymm13     /* a1 */
        vmulpd     %ymm13, %ymm5, %ymm13
        vmulpd     .LCM16(%rip), %ymm0, %ymm15
        vmulpd     .LCP56(%rip), %ymm1, %ymm6
        vaddpd     %ymm6, %ymm15, %ymm15
        vmulpd     .LCT26(%rip), %ymm2, %ymm6
        vaddpd     %ymm6, %ymm15, %ymm15
        vmulpd     %ymm15, %ymm13, %ymm13         /* T1 */
        vmulpd     .LC06(%rip), %ymm8, %ymm14     /* a2 */
        vmulpd     %ymm14, %ymm5, %ymm14
        vmulpd     .LCT26(%rip), %ymm1, %ymm15
        vmulpd     .LCP56(%rip), %ymm2, %ymm6
        vaddpd     %ymm6, %ymm15, %ymm15
        vmulpd     .LCM16(%rip), %ymm3, %ymm6
        vaddpd     %ymm6, %ymm15, %ymm15
        vmulpd     %ymm15, %ymm14, %ymm14         /* T2 */
        vaddpd     %ymm14, %ymm13, %ymm13
        vmulpd     .LC01(%rip), %ymm9, %ymm14     /* a3 */
        vmulpd     %ymm14, %ymm5, %ymm14
        vmulpd     .LCP116(%rip), %ymm2, %ymm15
        vmulpd     .LCM76(%rip), %ymm3, %ymm6
        vaddpd     %ymm6, %ymm15, %ymm15
        vmulpd     .LCT26(%rip), %ymm4, %ymm6
        vaddpd     %ymm6, %ymm15, %ymm15
        vmulpd     %ymm15, %ymm14, %ymm14         /* T3 */
        vaddpd     %ymm14, %ymm13, %ymm5          /* um */

        /* ---- flatness blend: x = f*x + (1-f)*s2 ---- */
        vmulpd     %ymm12, %ymm10, %ymm6          /* f*up */
        vsubpd     %ymm10, %ymm11, %ymm13         /* 1 - f */
        vmulpd     %ymm2, %ymm13, %ymm14          /* (1-f)*s2 */
        vaddpd     %ymm14, %ymm6, %ymm12          /* up */
        vmulpd     %ymm5, %ymm10, %ymm6           /* f*um */
        vmulpd     %ymm2, %ymm13, %ymm14
        vaddpd     %ymm14, %ymm6, %ymm5           /* um */

        /* ---- monotonicity: if (up-s2)*(s2-um) <= 0 -> up = um = s2 ---- */
        vsubpd     %ymm2, %ymm12, %ymm6           /* up - s2 */
        vsubpd     %ymm5, %ymm2, %ymm13           /* s2 - um */
        vmulpd     %ymm13, %ymm6, %ymm6
        vcmppd     $2, .LCZERO(%rip), %ymm6, %ymm14 /* LE_OQ: NaN -> false */
        vblendvpd  %ymm14, %ymm2, %ymm12, %ymm12
        vblendvpd  %ymm14, %ymm2, %ymm5, %ymm5

        /* ---- store (lane 3 of the 3-lane group is never stored) ---- */
.if \FULL
        vmovupd    %ymm12, (\OFF)(%r8)
        vmovupd    %ymm5, (\OFF)(%rcx)
.else
        vextractf128 $0x0, %ymm12, %xmm6
        vmovups    %xmm6, (\OFF)(%r8)
        vextractf128 $0x1, %ymm12, %xmm6
        vmovsd     %xmm6, (\OFF)+16(%r8)
        vextractf128 $0x0, %ymm5, %xmm6
        vmovups    %xmm6, (\OFF)(%rcx)
        vextractf128 $0x1, %ymm5, %xmm6
        vmovsd     %xmm6, (\OFF)+16(%rcx)
.endif
.endm

spark_weno:
        sub     $24, %rsp
        vmovsd  %xmm0, (%rsp)          /* smalldens */
        vmovsd  %xmm1, 8(%rsp)         /* smallpres */
        mov     %rdi, %r9              /* cell counter */
        mov     %rsi, %r11             /* q + 56*i   */
        vmovapd .LCONE(%rip), %ymm11   /* live 1.0 */

.Lloop:
        /* f = flat[i] broadcast */
        vmovsd  (%rdx), %xmm15
        vbroadcastsd %xmm15, %ymm10

        /* variables 0..3 (full vector), then 4..6 (three lanes) */
        WENO4   0, 1
        WENO4   32, 0

        /* density / pressure floors on both face states */
        vmovsd  (%r8), %xmm15
        vmaxsd  (%rsp), %xmm15, %xmm15
        vmovsd  %xmm15, (%r8)
        vmovsd  32(%r8), %xmm15
        vmaxsd  8(%rsp), %xmm15, %xmm15
        vmovsd  %xmm15, 32(%r8)
        vmovsd  (%rcx), %xmm15
        vmaxsd  (%rsp), %xmm15, %xmm15
        vmovsd  %xmm15, (%rcx)
        vmovsd  32(%rcx), %xmm15
        vmaxsd  8(%rsp), %xmm15, %xmm15
        vmovsd  %xmm15, 32(%rcx)

        add     $56, %r11
        add     $56, %r8
        add     $56, %rcx
        add     $8, %rdx
        dec     %r9
        jne     .Lloop

        add     $24, %rsp
        ret

/* ------------------------------------------------------------------ */
/*  Constants.  All vector constants are duplicated 4x and aligned    */
/*  to 32 bytes so they may be used directly as AVX memory operands.  */
/* ------------------------------------------------------------------ */
        .section .rodata

        .balign 32
.LC2:                                   /* 2.0 */
        .quad   0x4000000000000000, 0x4000000000000000
        .quad   0x4000000000000000, 0x4000000000000000

        .balign 32
.LC3:                                   /* 3.0 */
        .quad   0x4008000000000000, 0x4008000000000000
        .quad   0x4008000000000000, 0x4008000000000000

        .balign 32
.LC4:                                   /* 4.0 */
        .quad   0x4010000000000000, 0x4010000000000000
        .quad   0x4010000000000000, 0x4010000000000000

        .balign 32
.LC1312:                                /* 13.0/12.0 */
        .quad   0x3ff1555555555555, 0x3ff1555555555555
        .quad   0x3ff1555555555555, 0x3ff1555555555555

        .balign 32
.LC025:                                 /* 0.25 */
        .quad   0x3fd0000000000000, 0x3fd0000000000000
        .quad   0x3fd0000000000000, 0x3fd0000000000000

        .balign 32
.LCONE:                                 /* 1.0 */
        .quad   0x3ff0000000000000, 0x3ff0000000000000
        .quad   0x3ff0000000000000, 0x3ff0000000000000

        .balign 32
.LCEPS:                                 /* 1e-36 */
        .double 1.0e-36, 1.0e-36, 1.0e-36, 1.0e-36

        .balign 32
.LC01:                                  /* 0.1 */
        .quad   0x3fb999999999999a, 0x3fb999999999999a
        .quad   0x3fb999999999999a, 0x3fb999999999999a

        .balign 32
.LC06:                                  /* 0.6 */
        .quad   0x3fe3333333333333, 0x3fe3333333333333
        .quad   0x3fe3333333333333, 0x3fe3333333333333

        .balign 32
.LC03:                                  /* 0.3 */
        .quad   0x3fd3333333333333, 0x3fd3333333333333
        .quad   0x3fd3333333333333, 0x3fd3333333333333

        .balign 32
.LCT26:                                 /*  2.0/6.0 */
        .quad   0x3fd5555555555555, 0x3fd5555555555555
        .quad   0x3fd5555555555555, 0x3fd5555555555555

        .balign 32
.LCM76:                                 /* -7.0/6.0 */
        .quad   0xbff2aaaaaaaaaaab, 0xbff2aaaaaaaaaaab
        .quad   0xbff2aaaaaaaaaaab, 0xbff2aaaaaaaaaaab

        .balign 32
.LCP116:                                /* 11.0/6.0 */
        .quad   0x3ffd555555555555, 0x3ffd555555555555
        .quad   0x3ffd555555555555, 0x3ffd555555555555

        .balign 32
.LCM16:                                 /* -1.0/6.0 */
        .quad   0xbfc5555555555555, 0xbfc5555555555555
        .quad   0xbfc5555555555555, 0xbfc5555555555555

        .balign 32
.LCP56:                                 /* 5.0/6.0 */
        .quad   0x3feaaaaaaaaaaaab, 0x3feaaaaaaaaaaaab
        .quad   0x3feaaaaaaaaaaaab, 0x3feaaaaaaaaaaaab

        .balign 32
.LCABS:                                 /* |x| mask */
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff

        .balign 32
.LCZERO:
        .quad   0, 0, 0, 0
