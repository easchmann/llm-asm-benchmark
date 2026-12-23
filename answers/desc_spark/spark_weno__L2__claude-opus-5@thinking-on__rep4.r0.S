/* WENO-Z reconstruction, x86-64 / System V, AVX+AVX2 (no AVX-512, no FMA)
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 *   n        -> rdi
 *   q        -> rsi
 *   flat     -> rdx
 *   smalldens-> xmm0
 *   smallpres-> xmm1
 *   qm       -> rcx
 *   qp       -> r8
 *
 * Strategy: the 7 variables of one cell are processed with 4-wide AVX vectors
 * in two overlapping groups: variables 0..3 (byte offset 0 inside a cell) and
 * variables 3..6 (byte offset 24).  Variable 3 is computed twice with
 * identical results, so the overlapping store is harmless.
 */

        .text
        .globl  spark_weno
        .type   spark_weno,@function

/* ------------------------------------------------------------------ */
/*  macro: process one group of 4 variables of the current cell        */
/*    \off  : byte offset of the group inside a cell (0 or 24)         */
/*    \soff : byte offset of the "small value" vector on the stack     */
/* ------------------------------------------------------------------ */
.macro  WGROUP off, soff
        .set    OA, \off            /* q_{i-2} */
        .set    OB, \off+56         /* q_{i-1} */
        .set    OC, \off+112        /* q_{i}   */
        .set    OD, \off+168        /* q_{i+1} */
        .set    OE, \off+224        /* q_{i+2} */
        .set    OS, \soff

        vmovupd OA(%rsi), %ymm0             /* a = q_{i-2} */
        vmovupd OB(%rsi), %ymm1             /* b = q_{i-1} */
        vmovupd OC(%rsi), %ymm2             /* c = q_{i}   */
        vmovupd OD(%rsi), %ymm3             /* d = q_{i+1} */
        vmovupd OE(%rsi), %ymm4             /* e = q_{i+2} */

        /* -------- beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2 -> ymm11 */
        vmulpd  KTWO(%rip),   %ymm1,  %ymm14
        vsubpd  %ymm14,       %ymm0,  %ymm15
        vaddpd  %ymm2,        %ymm15, %ymm15
        vmulpd  %ymm15,       %ymm15, %ymm15
        vmulpd  K13_12(%rip), %ymm15, %ymm11
        vmulpd  KFOUR(%rip),  %ymm1,  %ymm14
        vsubpd  %ymm14,       %ymm0,  %ymm15
        vmulpd  KTHREE(%rip), %ymm2,  %ymm14
        vaddpd  %ymm14,       %ymm15, %ymm15
        vmulpd  %ymm15,       %ymm15, %ymm15
        vmulpd  K1_4(%rip),   %ymm15, %ymm15
        vaddpd  %ymm15,       %ymm11, %ymm11

        /* -------- beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2 -> ymm13 */
        vmulpd  KTWO(%rip),   %ymm3,  %ymm14
        vsubpd  %ymm14,       %ymm2,  %ymm15
        vaddpd  %ymm4,        %ymm15, %ymm15
        vmulpd  %ymm15,       %ymm15, %ymm15
        vmulpd  K13_12(%rip), %ymm15, %ymm13
        vmulpd  KTHREE(%rip), %ymm2,  %ymm14
        vmulpd  KFOUR(%rip),  %ymm3,  %ymm15
        vsubpd  %ymm15,       %ymm14, %ymm15
        vaddpd  %ymm4,        %ymm15, %ymm15
        vmulpd  %ymm15,       %ymm15, %ymm15
        vmulpd  K1_4(%rip),   %ymm15, %ymm15
        vaddpd  %ymm15,       %ymm13, %ymm13

        /* -------- beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2 -> ymm12 */
        vmulpd  KTWO(%rip),   %ymm2,  %ymm14
        vsubpd  %ymm14,       %ymm1,  %ymm15
        vaddpd  %ymm3,        %ymm15, %ymm15
        vmulpd  %ymm15,       %ymm15, %ymm15
        vmulpd  K13_12(%rip), %ymm15, %ymm12
        vsubpd  %ymm3,        %ymm1,  %ymm15
        vmulpd  %ymm15,       %ymm15, %ymm15
        vmulpd  K1_4(%rip),   %ymm15, %ymm15
        vaddpd  %ymm15,       %ymm12, %ymm12

        /* -------- P1 = 1/3 a - 7/6 b + 11/6 c -> ymm5 */
        vmulpd  K1_3(%rip),   %ymm0,  %ymm5
        vmulpd  K7_6(%rip),   %ymm1,  %ymm14
        vsubpd  %ymm14,       %ymm5,  %ymm5
        vmulpd  K11_6(%rip),  %ymm2,  %ymm14
        vaddpd  %ymm14,       %ymm5,  %ymm5

        /* -------- M1 = -1/6 a + 5/6 b + 1/3 c -> ymm6 */
        vmulpd  K5_6(%rip),   %ymm1,  %ymm6
        vmulpd  K1_6(%rip),   %ymm0,  %ymm14
        vsubpd  %ymm14,       %ymm6,  %ymm6
        vmulpd  K1_3(%rip),   %ymm2,  %ymm14
        vaddpd  %ymm14,       %ymm6,  %ymm6
        /* a (ymm0) is dead from here on */

        /* -------- P3 = 1/3 c + 5/6 d - 1/6 e -> ymm7 */
        vmulpd  K1_3(%rip),   %ymm2,  %ymm7
        vmulpd  K5_6(%rip),   %ymm3,  %ymm14
        vaddpd  %ymm14,       %ymm7,  %ymm7
        vmulpd  K1_6(%rip),   %ymm4,  %ymm14
        vsubpd  %ymm14,       %ymm7,  %ymm7

        /* -------- M3 = 11/6 c - 7/6 d + 1/3 e -> ymm8 */
        vmulpd  K11_6(%rip),  %ymm2,  %ymm8
        vmulpd  K7_6(%rip),   %ymm3,  %ymm14
        vsubpd  %ymm14,       %ymm8,  %ymm8
        vmulpd  K1_3(%rip),   %ymm4,  %ymm14
        vaddpd  %ymm14,       %ymm8,  %ymm8
        /* e (ymm4) is dead from here on */

        /* -------- P2 = -1/6 b + 5/6 c + 1/3 d -> ymm9 */
        vmulpd  K5_6(%rip),   %ymm2,  %ymm9
        vmulpd  K1_6(%rip),   %ymm1,  %ymm14
        vsubpd  %ymm14,       %ymm9,  %ymm9
        vmulpd  K1_3(%rip),   %ymm3,  %ymm14
        vaddpd  %ymm14,       %ymm9,  %ymm9

        /* -------- M2 = 1/3 b + 5/6 c - 1/6 d -> ymm10 */
        vmulpd  K1_3(%rip),   %ymm1,  %ymm10
        vmulpd  K5_6(%rip),   %ymm2,  %ymm14
        vaddpd  %ymm14,       %ymm10, %ymm10
        vmulpd  K1_6(%rip),   %ymm3,  %ymm14
        vsubpd  %ymm14,       %ymm10, %ymm14   /* keep in ymm14 a moment */
        vmovapd %ymm14,       %ymm10
        /* b (ymm1) and d (ymm3) are dead from here on */

        /* -------- tau5 = |beta1 - beta3| -> ymm14 */
        vsubpd  %ymm13,       %ymm11, %ymm14
        vandpd  KABS(%rip),   %ymm14, %ymm14

        /* -------- r_k = 1 + tau5/(beta_k + eps) */
        vaddpd  KEPS(%rip),   %ymm11, %ymm11
        vdivpd  %ymm11,       %ymm14, %ymm11
        vaddpd  KONE(%rip),   %ymm11, %ymm11   /* r1 */

        vaddpd  KEPS(%rip),   %ymm12, %ymm12
        vdivpd  %ymm12,       %ymm14, %ymm12
        vaddpd  KONE(%rip),   %ymm12, %ymm12   /* r2 */

        vaddpd  KEPS(%rip),   %ymm13, %ymm13
        vdivpd  %ymm13,       %ymm14, %ymm13
        vaddpd  KONE(%rip),   %ymm13, %ymm13   /* r3 */

        /* -------- plus side (gammas 0.1, 0.6, 0.3) */
        vmulpd  K0_6(%rip),   %ymm12, %ymm0    /* w2 = 0.6*r2 (shared) */
        vmulpd  K0_1(%rip),   %ymm11, %ymm14   /* 0.1*r1 */
        vmulpd  K0_3(%rip),   %ymm13, %ymm15   /* 0.3*r3 */
        vaddpd  %ymm0,        %ymm14, %ymm4
        vaddpd  %ymm15,       %ymm4,  %ymm4    /* sum+ */
        vmulpd  %ymm5,        %ymm14, %ymm1    /* *P1 */
        vmulpd  %ymm9,        %ymm0,  %ymm3    /* *P2 */
        vaddpd  %ymm3,        %ymm1,  %ymm1
        vmulpd  %ymm7,        %ymm15, %ymm3    /* *P3 */
        vaddpd  %ymm3,        %ymm1,  %ymm1
        vdivpd  %ymm4,        %ymm1,  %ymm1    /* WENO value, right face */

        /* -------- minus side (gammas 0.3, 0.6, 0.1) */
        vmulpd  K0_3(%rip),   %ymm11, %ymm14   /* 0.3*r1 */
        vmulpd  K0_1(%rip),   %ymm13, %ymm15   /* 0.1*r3 */
        vaddpd  %ymm0,        %ymm14, %ymm4
        vaddpd  %ymm15,       %ymm4,  %ymm4    /* sum- */
        vmulpd  %ymm6,        %ymm14, %ymm3    /* *M1 */
        vmulpd  %ymm10,       %ymm0,  %ymm5    /* *M2 */
        vaddpd  %ymm5,        %ymm3,  %ymm3
        vmulpd  %ymm8,        %ymm15, %ymm5    /* *M3 */
        vaddpd  %ymm5,        %ymm3,  %ymm3
        vdivpd  %ymm4,        %ymm3,  %ymm3    /* WENO value, left face */

        /* -------- flattening: u = f*weno + (1-f)*c */
        vbroadcastsd (%rdx),  %ymm4            /* f */
        vmovupd KONE(%rip),   %ymm5
        vsubpd  %ymm4,        %ymm5,  %ymm5    /* 1-f */
        vmulpd  %ymm2,        %ymm5,  %ymm5    /* (1-f)*c */
        vmulpd  %ymm4,        %ymm1,  %ymm1
        vaddpd  %ymm5,        %ymm1,  %ymm1    /* u+ */
        vmulpd  %ymm4,        %ymm3,  %ymm3
        vaddpd  %ymm5,        %ymm3,  %ymm3    /* u- */

        /* -------- monotonicity check: (u+ - c)(c - u-) <= 0 -> both = c */
        vsubpd  %ymm2,        %ymm1,  %ymm6
        vsubpd  %ymm3,        %ymm2,  %ymm7
        vmulpd  %ymm7,        %ymm6,  %ymm6
        vxorpd  %ymm7,        %ymm7,  %ymm7
        vcmppd  $2,           %ymm7,  %ymm6, %ymm6     /* prod <= 0 */
        vblendvpd %ymm6,      %ymm2,  %ymm1, %ymm1
        vblendvpd %ymm6,      %ymm2,  %ymm3, %ymm3

        /* -------- floors on density and pressure */
        vmovupd OS(%rsp),     %ymm7
        vmaxpd  %ymm7,        %ymm1,  %ymm1
        vmaxpd  %ymm7,        %ymm3,  %ymm3

        vmovupd %ymm1, \off(%r8)                /* qp */
        vmovupd %ymm3, \off(%rcx)               /* qm */
.endm

/* ------------------------------------------------------------------ */
spark_weno:
        subq    $104, %rsp

        /* build the two "small value" vectors on the stack:
         *   [rsp+ 0] = { smalldens, -inf, -inf, -inf }   (vars 0,1,2,3)
         *   [rsp+32] = { -inf, smallpres, -inf, -inf }   (vars 3,4,5,6)
         */
        vmovupd KNINF(%rip), %ymm2
        vmovupd %ymm2, (%rsp)
        vmovupd %ymm2, 32(%rsp)
        vmovsd  %xmm0, (%rsp)
        vmovsd  %xmm1, 40(%rsp)

        testq   %rdi, %rdi
        jle     .Ldone

.Lloop:
        WGROUP  0, 0
        WGROUP  24, 32

        addq    $56, %rsi
        addq    $56, %rcx
        addq    $56, %r8
        addq    $8,  %rdx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        vzeroupper
        addq    $104, %rsp
        ret

        .size   spark_weno, .-spark_weno

/* ------------------------------------------------------------------ */
        .section .rodata
        .align  32
K1_3:   .quad   0x3FD5555555555555, 0x3FD5555555555555
        .quad   0x3FD5555555555555, 0x3FD5555555555555
K1_6:   .quad   0x3FC5555555555555, 0x3FC5555555555555
        .quad   0x3FC5555555555555, 0x3FC5555555555555
K5_6:   .quad   0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB
        .quad   0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB
K7_6:   .quad   0x3FF2AAAAAAAAAAAB, 0x3FF2AAAAAAAAAAAB
        .quad   0x3FF2AAAAAAAAAAAB, 0x3FF2AAAAAAAAAAAB
K11_6:  .quad   0x3FFD555555555555, 0x3FFD555555555555
        .quad   0x3FFD555555555555, 0x3FFD555555555555
K13_12: .quad   0x3FF1555555555555, 0x3FF1555555555555
        .quad   0x3FF1555555555555, 0x3FF1555555555555
K1_4:   .quad   0x3FD0000000000000, 0x3FD0000000000000
        .quad   0x3FD0000000000000, 0x3FD0000000000000
KTWO:   .quad   0x4000000000000000, 0x4000000000000000
        .quad   0x4000000000000000, 0x4000000000000000
KTHREE: .quad   0x4008000000000000, 0x4008000000000000
        .quad   0x4008000000000000, 0x4008000000000000
KFOUR:  .quad   0x4010000000000000, 0x4010000000000000
        .quad   0x4010000000000000, 0x4010000000000000
KONE:   .quad   0x3FF0000000000000, 0x3FF0000000000000
        .quad   0x3FF0000000000000, 0x3FF0000000000000
K0_1:   .quad   0x3FB999999999999A, 0x3FB999999999999A
        .quad   0x3FB999999999999A, 0x3FB999999999999A
K0_6:   .quad   0x3FE3333333333333, 0x3FE3333333333333
        .quad   0x3FE3333333333333, 0x3FE3333333333333
K0_3:   .quad   0x3FD3333333333333, 0x3FD3333333333333
        .quad   0x3FD3333333333333, 0x3FD3333333333333
KEPS:   .double 1e-36, 1e-36, 1e-36, 1e-36
KABS:   .quad   0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
        .quad   0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
KNINF:  .quad   0xFFF0000000000000, 0xFFF0000000000000
        .quad   0xFFF0000000000000, 0xFFF0000000000000

        .section .note.GNU-stack,"",@progbits
