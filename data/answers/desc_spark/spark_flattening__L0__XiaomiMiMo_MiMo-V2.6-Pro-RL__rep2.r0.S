/* ------------------------------------------------------------------
 *  void spark_flattening(long n, const double *q, double *flat);
 *
 *  System V AMD64:  rdi = n,  rsi = q,  rdx = flat
 *
 *  q[7*(c+3)+v] is field v of cell c  ->  byte offset 56*c + 8*v + 168.
 *  So a pointer rsi = q + 168 + 56*i points at cell i / DENS, and the
 *  field v of cell (i+k) lives at  (56*k + 8*v)(%rsi).
 *
 *  Field byte offsets within a cell:  DENS 0, VELX 8, VELY 16, VELZ 24,
 *                                     PRES 32, GAMC 40, RHOE 48.
 *
 *  Only caller-saved registers and the low XMM registers are used, the
 *  stack is untouched and no call is performed.
 *
 *  FP notes: every min/max/select of the C code is reproduced exactly
 *  by SSE MIN/MAX semantics (the second source operand of MINSS/MAXSS
 *  is written to the result when the comparison is false, when the
 *  values are both zeroes, or when a NaN is involved) and by the
 *  blend mask built from a scalar compare, so the results are the same
 *  as the C version, including NaN and signed-zero cases.  The
 *  constants 0.85-0.75 and 0.75-0.25 are subtracted at run time so the
 *  divisors are bit-identical to the ones the C expression yields.
 * ------------------------------------------------------------------ */

/* FLAT_STEP k  --  one inner-loop iteration, ii = i + k  (k = -1, 0, +1);
 *                  its result is folded into m (xmm10) with the same min.
 *  Needed values for ii = i+k:
 *    P(ii+1) : 56k+ 88   P(ii-1) : 56k- 24
 *    P(ii+2) : 56k+144   P(ii-2) : 56k- 80
 *    G(ii)   : 56k+ 40   P(ii)   : 56k+ 32
 *    V(ii+1) : 56k+ 64   V(ii-1) : 56k- 48
 *
 *  Register use inside the macro:
 *    xmm0  ad = |dp|      (kept for z)     xmm1  |dp2| / divisor
 *    xmm2  dp2, later VELX(ii+1)           xmm3  P(ii-2), later VELX(ii-1)
 *    xmm5  beta                            xmm6  f
 *    xmm7  gamma*pressure, z               xmm8  fz
 *    xmm9  comparison mask
 *    xmm10 m        xmm11 1.0      xmm12 0.85   xmm13 (0.85-0.75)
 *    xmm14 0.75     xmm15 (0.75-0.25)
 */
        .macro FLAT_STEP k
        /* dp  = P(ii+1) - P(ii-1),  dp2 = P(ii+2) - P(ii-2) */
        vmovsd   (\k+88)(%rsi), %xmm0
        vmovsd   (\k-24)(%rsi), %xmm1
        vsubsd   %xmm1, %xmm0, %xmm0              /* dp  */
        vmovsd   (\k+144)(%rsi), %xmm2
        vmovsd   (\k-80)(%rsi), %xmm3
        vsubsd   %xmm3, %xmm2, %xmm2              /* dp2 */

        /* ad = |dp|, ad2 = |dp2| (pressures are positive, so dp is never -0) */
        vandpd   .LC_abs(%rip), %xmm0, %xmm0      /* ad  */
        vandpd   .LC_abs(%rip), %xmm2, %xmm1      /* ad2 */

        /* beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99) */
        vmaxsd   .LC_tiny(%rip), %xmm1, %xmm1     /* max(ad2, 1e-99) */
        vdivsd   %xmm1, %xmm0, %xmm5              /* beta */

        /* f = clamp( (0.85 - beta) / (0.85 - 0.75), 0.0, 1.0 ) */
        vsubsd   %xmm5, %xmm12, %xmm6             /* 0.85 - beta */
        vdivsd   %xmm13, %xmm6, %xmm6             /* f */
        vminsd   %xmm11, %xmm6, %xmm6             /* f = f < 1 ? f : 1 */
        vmaxsd   .LC_zero(%rip), %xmm6, %xmm6     /* f = f > 0 ? f : 0 */

        /* z = ad / (GAMC(ii) * PRES(ii)) */
        vmovsd   (\k+40)(%rsi), %xmm7             /* gamma */
        vmulsd   (\k+32)(%rsi), %xmm7, %xmm7      /* gamma * pressure */
        vdivsd   %xmm7, %xmm0, %xmm7              /* z */

        /* fz = min( (0.75 - z) / (0.75 - 0.25), 1.0 ) */
        vsubsd   %xmm7, %xmm14, %xmm8             /* 0.75 - z */
        vdivsd   %xmm15, %xmm8, %xmm8             /* fz */
        vminsd   %xmm11, %xmm8, %xmm8             /* fz = fz < 1 ? fz : 1 */

        /* if (VELX(ii+1) < VELX(ii-1)) f = max(f, fz); else f = 1.0 */
        vmovsd   (\k+64)(%rsi), %xmm2             /* A = VELX(ii+1) */
        vmovsd   (\k-48)(%rsi), %xmm3             /* B = VELX(ii-1) */
        vcmpsd   $1, %xmm3, %xmm2, %xmm9          /* mask = (A < B) ? ~0 : 0 */
        vmaxsd   %xmm8, %xmm6, %xmm6              /* g = f > fz ? f : fz */
        vblendvpd %xmm9, %xmm6, %xmm11, %xmm6     /* f = mask ? g : 1.0 */

        /* m = m < f ? m : f */
        vminsd   %xmm6, %xmm10, %xmm10
        .endm


        .text
        .p2align 4
        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        testq   %rdi, %rdi                       /* n <= 0: nothing to do */
        jle     .Ldone

        /* run-time computed divisors, bit-exact with the C expression */
        vmovsd  .LC_1_0(%rip), %xmm11
        vmovsd  .LC_085(%rip), %xmm12
        vmovsd  .LC_075(%rip), %xmm14
        vsubsd  %xmm14, %xmm12, %xmm13           /* 0.85 - 0.75 */
        vmovsd  .LC_025(%rip), %xmm0
        vsubsd  %xmm0, %xmm14, %xmm15            /* 0.75 - 0.25 = 0.5 */

        leaq    168(%rsi), %rsi                  /* rsi -> Q(0, DENS) */

        .p2align 4
.Lloop:
        vmovapd %xmm11, %xmm10                   /* m = 1.0 */
        FLAT_STEP -56                            /* ii = i - 1 */
        FLAT_STEP 0                              /* ii = i     */
        FLAT_STEP 56                             /* ii = i + 1 */
        vmovsd  %xmm10, (%rdx)                   /* flat[i] = m */

        addq    $56, %rsi                        /* next cell */
        addq    $8, %rdx                         /* next output slot */
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening


        .section .rodata
        .p2align 5
.LC_abs:                                        /* sign-clearing mask */
        .quad  0x7fffffffffffffff, 0x7fffffffffffffff
        .p2align 3
.LC_1_0:        .double 1.0
.LC_085:        .double 0.85
.LC_075:        .double 0.75
.LC_025:        .double 0.25
.LC_zero:       .double 0.0
.LC_tiny:       .double 1e-99
