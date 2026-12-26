/* spark_weno.S - WENO-Z reconstruction, x86-64 SysV ABI, AT&T syntax */
        .text
        .globl spark_weno
        .type spark_weno,@function

        .section .rodata
        .align 8
C1_3:    .double 0.3333333333333333
C1_6:    .double 0.16666666666666666
C5_6:    .double 0.8333333333333334
C7_6:    .double 1.1666666666666667
C11_6:   .double 1.8333333333333333
C13_12:  .double 1.0833333333333333
C1_4:    .double 0.25
CEPS:    .double 1e-36
CONE:    .double 1.0
CTWO:    .double 2.0
CTHREE:  .double 3.0
CFOUR:   .double 4.0
CGA:     .double 0.1
CGB:     .double 0.6
CGC:     .double 0.3
        .align 16
ABSMASK: .quad 0x7FFFFFFFFFFFFFFF
         .quad 0x7FFFFFFFFFFFFFFF

/*
 * Per-variable WENO-Z computation.
 * \voff : byte displacement of variable within a 7-double cell block (0,8,...,48)
 * \clamp: 0 = no clamp, 1 = clamp with smalldens(xmm14), 2 = clamp with smallpres(xmm15)
 *
 * Expects:
 *   %rsi -> base pointer such that \voff(%rsi) is q value of current cell i, this variable
 *   %rcx -> qm output base for current cell i (variable at \voff(%rcx))
 *   %r8  -> qp output base for current cell i (variable at \voff(%r8))
 *   %xmm13 = f (flat value for current cell), %xmm14 = smalldens, %xmm15 = smallpres
 */
        .macro WENOVAR voff, clamp
        movsd   \voff-112(%rsi), %xmm0   /* qm2 */
        movsd   \voff-56(%rsi), %xmm1    /* qm1 */
        movsd   \voff(%rsi), %xmm2       /* q0  */
        movsd   \voff+56(%rsi), %xmm3    /* qp1 */
        movsd   \voff+112(%rsi), %xmm4   /* qp2 */

        /* P1 = 1/3*qm2 - 7/6*qm1 + 11/6*q0 -> xmm5 */
        movsd   %xmm0, %xmm5
        mulsd   C1_3(%rip), %xmm5
        movsd   %xmm1, %xmm6
        mulsd   C7_6(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   C11_6(%rip), %xmm6
        addsd   %xmm6, %xmm5

        /* P2 = -1/6*qm1 + 5/6*q0 + 1/3*qp1 -> xmm6 */
        movsd   %xmm2, %xmm6
        mulsd   C5_6(%rip), %xmm6
        movsd   %xmm1, %xmm7
        mulsd   C1_6(%rip), %xmm7
        subsd   %xmm7, %xmm6
        movsd   %xmm3, %xmm7
        mulsd   C1_3(%rip), %xmm7
        addsd   %xmm7, %xmm6

        /* P3 = 1/3*q0 + 5/6*qp1 - 1/6*qp2 -> xmm7 */
        movsd   %xmm2, %xmm7
        mulsd   C1_3(%rip), %xmm7
        movsd   %xmm3, %xmm8
        mulsd   C5_6(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm4, %xmm8
        mulsd   C1_6(%rip), %xmm8
        subsd   %xmm8, %xmm7

        /* M1 = -1/6*qm2 + 5/6*qm1 + 1/3*q0 -> xmm8 */
        movsd   %xmm1, %xmm8
        mulsd   C5_6(%rip), %xmm8
        movsd   %xmm0, %xmm9
        mulsd   C1_6(%rip), %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm2, %xmm9
        mulsd   C1_3(%rip), %xmm9
        addsd   %xmm9, %xmm8

        /* M2 = 1/3*qm1 + 5/6*q0 - 1/6*qp1 -> xmm9 */
        movsd   %xmm1, %xmm9
        mulsd   C1_3(%rip), %xmm9
        movsd   %xmm2, %xmm10
        mulsd   C5_6(%rip), %xmm10
        addsd   %xmm10, %xmm9
        movsd   %xmm3, %xmm10
        mulsd   C1_6(%rip), %xmm10
        subsd   %xmm10, %xmm9

        /* M3 = 11/6*q0 - 7/6*qp1 + 1/3*qp2 -> xmm10 */
        movsd   %xmm2, %xmm10
        mulsd   C11_6(%rip), %xmm10
        movsd   %xmm3, %xmm11
        mulsd   C7_6(%rip), %xmm11
        subsd   %xmm11, %xmm10
        movsd   %xmm4, %xmm11
        mulsd   C1_3(%rip), %xmm11
        addsd   %xmm11, %xmm10

        /* beta1 (uses qm2,qm1,q0) -> stored into xmm0 */
        movsd   %xmm1, %xmm11
        mulsd   CTWO(%rip), %xmm11
        movsd   %xmm0, %xmm12
        subsd   %xmm11, %xmm12
        addsd   %xmm2, %xmm12
        mulsd   %xmm12, %xmm12
        mulsd   C13_12(%rip), %xmm12

        movsd   %xmm1, %xmm11
        mulsd   CFOUR(%rip), %xmm11
        subsd   %xmm11, %xmm0
        movsd   %xmm2, %xmm11
        mulsd   CTHREE(%rip), %xmm11
        addsd   %xmm11, %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   C1_4(%rip), %xmm0
        addsd   %xmm12, %xmm0          /* xmm0 = beta1 */

        /* beta2 (uses qm1,q0,qp1) -> stored into xmm1 */
        movsd   %xmm2, %xmm11
        mulsd   CTWO(%rip), %xmm11
        movsd   %xmm1, %xmm12
        subsd   %xmm11, %xmm12
        addsd   %xmm3, %xmm12
        mulsd   %xmm12, %xmm12
        mulsd   C13_12(%rip), %xmm12

        movsd   %xmm1, %xmm11
        subsd   %xmm3, %xmm11
        mulsd   %xmm11, %xmm11
        mulsd   C1_4(%rip), %xmm11
        addsd   %xmm11, %xmm12
        movsd   %xmm12, %xmm1           /* xmm1 = beta2 */

        /* beta3 (uses q0,qp1,qp2) -> stored into xmm4 */
        movsd   %xmm3, %xmm11
        mulsd   CTWO(%rip), %xmm11
        movsd   %xmm2, %xmm12
        subsd   %xmm11, %xmm12
        addsd   %xmm4, %xmm12
        mulsd   %xmm12, %xmm12
        mulsd   C13_12(%rip), %xmm12

        movsd   %xmm2, %xmm11
        mulsd   CTHREE(%rip), %xmm11
        mulsd   CFOUR(%rip), %xmm3      /* xmm3 = 4*qp1 (qp1 no longer needed) */
        subsd   %xmm3, %xmm11
        addsd   %xmm4, %xmm11
        mulsd   %xmm11, %xmm11
        mulsd   C1_4(%rip), %xmm11
        addsd   %xmm12, %xmm11
        movsd   %xmm11, %xmm4            /* xmm4 = beta3 */

        /* tau5 = |beta1 - beta3| -> xmm11 */
        movsd   %xmm0, %xmm11
        subsd   %xmm4, %xmm11
        andpd   ABSMASK(%rip), %xmm11

        /* w1 = 1 + tau5/(beta1+eps) -> xmm0 */
        movsd   %xmm0, %xmm12
        addsd   CEPS(%rip), %xmm12
        movsd   %xmm11, %xmm0
        divsd   %xmm12, %xmm0
        addsd   CONE(%rip), %xmm0

        /* w2 = 1 + tau5/(beta2+eps) -> xmm1 */
        movsd   %xmm1, %xmm12
        addsd   CEPS(%rip), %xmm12
        movsd   %xmm11, %xmm1
        divsd   %xmm12, %xmm1
        addsd   CONE(%rip), %xmm1

        /* w3 = 1 + tau5/(beta3+eps) -> xmm4 */
        movsd   %xmm4, %xmm12
        addsd   CEPS(%rip), %xmm12
        movsd   %xmm11, %xmm4
        divsd   %xmm12, %xmm4
        addsd   CONE(%rip), %xmm4

        /* u_plus_recon using P1,P2,P3 (xmm5,xmm6,xmm7) and w1,w2,w3 (xmm0,xmm1,xmm4) */
        movsd   %xmm0, %xmm12
        mulsd   CGA(%rip), %xmm12
        movsd   %xmm12, %xmm3
        mulsd   %xmm5, %xmm12
        movsd   %xmm12, %xmm11

        movsd   %xmm1, %xmm12
        mulsd   CGB(%rip), %xmm12
        addsd   %xmm12, %xmm3
        mulsd   %xmm6, %xmm12
        addsd   %xmm12, %xmm11

        movsd   %xmm4, %xmm12
        mulsd   CGC(%rip), %xmm12
        addsd   %xmm12, %xmm3
        mulsd   %xmm7, %xmm12
        addsd   %xmm12, %xmm11

        divsd   %xmm3, %xmm11            /* xmm11 = u_plus_recon */

        subsd   %xmm2, %xmm11
        mulsd   %xmm13, %xmm11
        addsd   %xmm2, %xmm11
        movsd   %xmm11, %xmm5            /* xmm5 = u_plus */

        /* u_minus_recon using M1,M2,M3 (xmm8,xmm9,xmm10) and w1,w2,w3 (xmm0,xmm1,xmm4) */
        movsd   %xmm0, %xmm12
        mulsd   CGC(%rip), %xmm12
        movsd   %xmm12, %xmm3
        mulsd   %xmm8, %xmm12
        movsd   %xmm12, %xmm11

        movsd   %xmm1, %xmm12
        mulsd   CGB(%rip), %xmm12
        addsd   %xmm12, %xmm3
        mulsd   %xmm9, %xmm12
        addsd   %xmm12, %xmm11

        movsd   %xmm4, %xmm12
        mulsd   CGA(%rip), %xmm12
        addsd   %xmm12, %xmm3
        mulsd   %xmm10, %xmm12
        addsd   %xmm12, %xmm11

        divsd   %xmm3, %xmm11             /* xmm11 = u_minus_recon */

        subsd   %xmm2, %xmm11
        mulsd   %xmm13, %xmm11
        addsd   %xmm2, %xmm11
        movsd   %xmm11, %xmm6             /* xmm6 = u_minus */

        /* monotonicity check */
        movsd   %xmm5, %xmm7
        subsd   %xmm2, %xmm7              /* u_plus - q0 */
        movsd   %xmm2, %xmm8
        subsd   %xmm6, %xmm8              /* q0 - u_minus */
        mulsd   %xmm8, %xmm7              /* cond */
        pxor    %xmm9, %xmm9
        ucomisd %xmm9, %xmm7
        ja      1f
        movsd   %xmm2, %xmm5
        movsd   %xmm2, %xmm6
1:

        .if \clamp == 1
        maxsd   %xmm14, %xmm5
        maxsd   %xmm14, %xmm6
        .endif
        .if \clamp == 2
        maxsd   %xmm15, %xmm5
        maxsd   %xmm15, %xmm6
        .endif

        movsd   %xmm5, \voff(%r8)
        movsd   %xmm6, \voff(%rcx)
        .endm

        .text
spark_weno:
        movapd  %xmm0, %xmm14          /* smalldens */
        movapd  %xmm1, %xmm15          /* smallpres */
        addq    $112, %rsi             /* point to cell0, var0 */

.Lloop:
        movsd   (%rdx), %xmm13         /* f = flat[i] */

        WENOVAR 0, 1    /* density  */
        WENOVAR 8, 0    /* x-vel    */
        WENOVAR 16, 0   /* y-vel    */
        WENOVAR 24, 0   /* z-vel    */
        WENOVAR 32, 2   /* pressure */
        WENOVAR 40, 0   /* gamma    */
        WENOVAR 48, 0   /* int. energy */

        addq    $56, %rsi
        addq    $8, %rdx
        addq    $56, %rcx
        addq    $56, %r8
        decq    %rdi
        jnz     .Lloop

        ret
        .size spark_weno, .-spark_weno
