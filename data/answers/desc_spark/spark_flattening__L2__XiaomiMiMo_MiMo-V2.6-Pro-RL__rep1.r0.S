/*
 * spark_flattening
 *
 *   void spark_flattening(long n, const double *q, double *flat);
 *
 * q holds (n+6) cells, numbered -3 .. n+2, 7 doubles per cell:
 *   0 density, 1 x-velocity, 2 y-velocity, 3 z-velocity,
 *   4 pressure, 5 gamma, 6 internal energy per unit volume
 * i.e. field v of cell i is q[7*(i+3)+v].
 *
 * For every cell j = -1 .. n:
 *     dp  = |p_{j+1} - p_{j-1}|
 *     b   = dp / max(eta, |p_{j+2} - p_{j-2}|),  eta = 1e-99
 *     Z   = dp / (gamma_j * p_j)
 *     a   = max(0, min(1, (0.85 - b) / (0.85 - 0.75)))
 *     c   = min(1, (0.75 - Z) / (0.75 - 0.25))
 *     f_j = max(a, c)  if u_{j+1} < u_{j-1}, else f_j = 1
 * and for i = 0 .. n-1:
 *     flat[i] = min(f_{i-1}, f_i, f_{i+1}).
 *
 * The f_j values are produced in increasing order; the last three live in
 * %xmm13 / %xmm14 / %xmm7 and the running minimum is stored directly, so the
 * whole computation needs no scratch memory and one single pass over q.
 *
 * %rsi always addresses the first double of the *current* cell j,
 * &q[7*(j+3)], and advances 7 doubles (56 bytes) per cell.  Byte offsets of
 * the fields that are read, relative to that pointer:
 *      p_{j-2}-80   p_{j-1}-24   p_j +32   p_{j+1}+88   p_{j+2}+144
 *      u_{j-1}-48   u_{j+1}+64   gamma_j +40
 * The cells j-2 .. j+2 of j = -1 .. n cover -3 .. n+2, exactly the bounds of q.
 */

        .text

/*
 * FJ dst  --  compute f_j of the cell pointed to by %rsi into XMM dst.
 *   clobbers %xmm0 - %xmm5
 *   %xmm12 must hold  0.85 - 0.75  (the ramp divisor)
 */
        .macro  FJ      dst
        /* dp = |p_{j+1} - p_{j-1}| */
        movsd   88(%rsi), %xmm0             /* p_{j+1}                 */
        movsd  -24(%rsi), %xmm1             /* p_{j-1}                 */
        subsd   %xmm1, %xmm0
        andpd   .Labs(%rip), %xmm0

        /* b = dp / max(eta, |p_{j+2} - p_{j-2}|) */
        movsd   144(%rsi), %xmm1            /* p_{j+2}                 */
        movsd  -80(%rsi), %xmm2             /* p_{j-2}                 */
        subsd   %xmm2, %xmm1
        andpd   .Labs(%rip), %xmm1
        maxsd   .Leta(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                /* b                       */

        /* Z = dp / (gamma_j * p_j) */
        movsd   32(%rsi), %xmm3             /* p_j                     */
        movsd   40(%rsi), %xmm4             /* gamma_j                 */
        mulsd   %xmm3, %xmm4
        divsd   %xmm4, %xmm0                /* Z  (dp is consumed)     */

        /* a = max(0, min(1, (0.85 - b) / (0.85 - 0.75))) */
        movsd   .L085(%rip), %xmm5
        subsd   %xmm2, %xmm5                /* 0.85 - b                */
        divsd   %xmm12, %xmm5               /* / (0.85 - 0.75)         */
        minsd   .Lone(%rip), %xmm5
        maxsd   .Lzero(%rip), %xmm5         /* a                       */

        /* c = min(1, (0.75 - Z) / (0.75 - 0.25)) */
        movsd   .L075(%rip), %xmm1
        subsd   %xmm0, %xmm1                /* 0.75 - Z                */
        divsd   .Lhalf(%rip), %xmm1         /* / (0.75 - 0.25) = /0.5  */
        minsd   .Lone(%rip), %xmm1          /* c                       */

        /* f = (u_{j+1} < u_{j-1}) ? max(a, c) : 1 */
        maxsd   %xmm1, %xmm5                /* max(a, c)               */
        movsd   .Lone(%rip), \dst           /* default 1.0             */
        movsd   64(%rsi), %xmm3             /* u_{j+1}                 */
        comisd  -48(%rsi), %xmm3            /* compare against u_{j-1} */
        jnc     1f
        movapd  %xmm5, \dst
1:
        .endm

        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        /* %xmm12 = 0.85 - 0.75, evaluated exactly as in the C expression */
        movsd   .L085(%rip), %xmm12
        subsd   .L075(%rip), %xmm12

        /* first cell to process is j = -1:  &q[7*(-1+3)] = q + 14 doubles */
        leaq    112(%rsi), %rsi

        FJ      %xmm13                      /* f_{-1} fill the window   */
        addq    $56, %rsi
        FJ      %xmm14                      /* f_0                      */
        addq    $56, %rsi

        /* j = 1 .. n : one iteration per output cell                    */
.Lloop:
        FJ      %xmm7                       /* f_j                      */
        movapd  %xmm13, %xmm8
        minsd   %xmm14, %xmm8
        minsd   %xmm7, %xmm8                /* min(f_{j-2},f_{j-1},f_j) */
        movsd   %xmm8, (%rdx)               /* flat[j-1]                */
        addq    $8, %rdx
        movapd  %xmm14, %xmm13
        movapd  %xmm7, %xmm14
        addq    $56, %rsi
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .p2align 4
.Labs:  .quad   0x7fffffffffffffff, 0x7fffffffffffffff   /* sign-bit mask  */
.Leta:  .double 1e-99
.L085:  .double 0.85
.L075:  .double 0.75
.Lhalf: .double 0.5
.Lone:  .double 1.0
.Lzero: .double 0.0

        .section .note.GNU-stack,"",@progbits
