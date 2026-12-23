/* spark_flattening: PPM-style flattening coefficients
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * q has n+6 cells numbered -3 .. n+2, 7 doubles each:
 *   0 density, 1 u(x-vel), 2 v, 3 w, 4 pressure, 5 gamma, 6 eint
 *   value v of cell i is q[7*(i+3)+v], so cell i starts at
 *   byte offset 56*i + 168 from q.
 */

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

/* -----------------------------------------------------------------
 * CALC_F ptr : compute f_j into %xmm0
 *
 *   \ptr -> density field of cell j.  Cell j+k is at \ptr + 56*k.
 *   byte offsets used (field offset + 56*k):
 *     p_{j-2} = 32 - 112 = -80     u_{j-1} =  8 -  56 = -48
 *     p_{j-1} = 32 -  56 = -24     u_{j+1} =  8 +  56 =  64
 *     p_j     = 32              gamma_j   = 40
 *     p_{j+1} = 32 +  56 =  88
 *     p_{j+2} = 32 + 112 = 144
 *
 *   dp   = |p_{j+1} - p_{j-1}|
 *   b    = dp / max(eta, |p_{j+2} - p_{j-2}|)
 *   a    = max(0, min(1, (0.85 - b)/0.10))
 *   Z    = dp / (gamma_j * p_j)
 *   f    = max(a, min(1, (0.75 - Z)/0.50))   if u_{j+1} < u_{j-1}
 *        = 1                                 otherwise
 *
 * clobbers %xmm0, %xmm3-%xmm7 ; constants live in %xmm8-%xmm15
 * ----------------------------------------------------------------- */
.macro  CALC_F ptr
    vmovsd      -80(\ptr), %xmm3            /* p_{j-2}                 */
    vmovsd      -24(\ptr), %xmm4            /* p_{j-1}                 */
    vmovsd      144(\ptr), %xmm5            /* p_{j+2}                 */
    vmovsd       88(\ptr), %xmm6            /* p_{j+1}                 */

    vsubsd      %xmm4, %xmm6, %xmm6         /* p_{j+1} - p_{j-1}       */
    vandpd      %xmm15, %xmm6, %xmm6        /* dp = |.|                */
    vsubsd      %xmm3, %xmm5, %xmm7         /* p_{j+2} - p_{j-2}       */
    vandpd      %xmm15, %xmm7, %xmm7        /* |.|                     */
    vmaxsd      %xmm14, %xmm7, %xmm7        /* max(eta, |.|)           */
    vdivsd      %xmm7, %xmm6, %xmm0         /* b_j                     */

    vsubsd      %xmm0, %xmm8, %xmm0         /* 0.85 - b_j              */
    vmulsd      %xmm9, %xmm0, %xmm0         /* /(0.85-0.75)            */
    vminsd      %xmm12, %xmm0, %xmm0        /* min(1, .)               */
    vmaxsd      %xmm13, %xmm0, %xmm0        /* a_j = max(0, .)         */

    vmovsd       32(\ptr), %xmm5            /* p_j                     */
    vmulsd       40(\ptr), %xmm5, %xmm5     /* gamma_j * p_j  ( > 0 )  */
    vdivsd      %xmm5, %xmm6, %xmm6         /* Z_j                     */
    vsubsd      %xmm6, %xmm10, %xmm6        /* 0.75 - Z_j              */
    vmulsd      %xmm11, %xmm6, %xmm6        /* /(0.75-0.25)            */
    vminsd      %xmm12, %xmm6, %xmm6        /* min(1, .)               */
    vmaxsd      %xmm6, %xmm0, %xmm0         /* max(a_j, .)             */

    vmovsd       64(\ptr), %xmm3            /* u_{j+1}                 */
    vmovsd      -48(\ptr), %xmm4            /* u_{j-1}                 */
    vcmpltsd    %xmm4, %xmm3, %xmm3         /* u_{j+1} < u_{j-1} ?     */
    vblendvpd   %xmm3, %xmm0, %xmm12, %xmm0 /* false -> f_j = 1.0      */
.endm

spark_flattening:
    testq       %rdi, %rdi
    jle         .Lret                       /* n < 1: nothing to do    */

    /* load constants */
    vmovsd      .Lc085(%rip), %xmm8         /* 0.85                    */
    vmovsd      .Lc10(%rip), %xmm9          /* 1/(0.85-0.75) = 10.0    */
    vmovsd      .Lc075(%rip), %xmm10        /* 0.75                    */
    vmovsd      .Lc2(%rip), %xmm11          /* 1/(0.75-0.25) = 2.0     */
    vmovsd      .Lone(%rip), %xmm12         /* 1.0                     */
    vxorpd      %xmm13, %xmm13, %xmm13      /* 0.0                     */
    vmovsd      .Leta(%rip), %xmm14         /* 1e-99                   */
    vmovsd      .Labsmask(%rip), %xmm15     /* 0x7fff...  (fabs)       */

    /* rolling window: xmm1 = f_{i-1}, xmm2 = f_i, xmm0 = f_{i+1}
     * rcx walks the cells; prime it with j = -1, then j = 0.        */
    leaq        112(%rsi), %rcx             /* cell -1 (56*(-1)+168)   */
    CALC_F      %rcx
    vmovapd     %xmm0, %xmm1                /* f_{-1}                  */

    addq        $56, %rcx                   /* cell 0                  */
    CALC_F      %rcx
    vmovapd     %xmm0, %xmm2                /* f_0                     */

    xorl        %r8d, %r8d                  /* i = 0                   */

.Lloop:
    addq        $56, %rcx                   /* cell i+1                */
    CALC_F      %rcx                        /* f_{i+1} -> xmm0         */

    vminsd      %xmm2, %xmm1, %xmm3         /* min(f_{i-1}, f_i)       */
    vminsd      %xmm0, %xmm3, %xmm3         /* min(., f_{i+1})         */
    vmovsd      %xmm3, (%rdx,%r8,8)         /* flat[i]                 */

    vmovapd     %xmm2, %xmm1                /* shift the window       */
    vmovapd     %xmm0, %xmm2

    addq        $1, %r8
    cmpq        %rdi, %r8
    jb          .Lloop

.Lret:
    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .align  8
.Lc085:     .double 0.85
.Lc10:      .double 10.0                    /* 1/(0.85-0.75)           */
.Lc075:     .double 0.75
.Lc2:       .double 2.0                     /* 1/(0.75-0.25)           */
.Lone:      .double 1.0
.Leta:      .double 1e-99
.Labsmask:  .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
