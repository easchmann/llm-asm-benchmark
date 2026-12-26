    .text
    .globl spark_flattening
    .type spark_flattening, @function

/* ---------------------------------------------------------------
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * Cell j, component v  ->  q[7*(j+3)+v]  ->  byte 56*(j+3)+8*v
 *   v=1 : x-velocity      v=4 : pressure      v=5 : gamma
 *
 * flat[i] = min( f(i-1), f(i), f(i+1) ),  i = 0..n-1
 * so f is needed for cells -1 .. n, touching pressures of
 * cells -3 .. n+2, exactly the supplied range.
 *
 * Constants in registers:
 *   xmm8  = 1.0      xmm9  = 0.0     xmm10 = 1e-99
 *   xmm11 = 0.85     xmm12 = 10.0    (1/(0.85-0.75))
 *   xmm13 = 0.75     xmm14 = 2.0     (1/(0.75-0.25))
 *   xmm15 = 0x7fffffffffffffff (fabs mask)
 * --------------------------------------------------------------- */

/* Compute f for the cell whose base byte address is in %r8, leaving
 * the result in \dst.  Clobbers xmm0..xmm5.  Offsets relative to the
 * cell base (= q + 56*(j+3)):
 *   j-2 : -112 | j-1 : -56 | j : 0 | j+1 : +56 | j+2 : +112
 *   pressure +32, x-velocity +8, gamma +40
 */
.macro FLAT dst
    /* d1 = |p[j+1] - p[j-1]| */
    vmovsd   88(%r8), %xmm0           /* p[j+1] : 56+32 */
    vsubsd  -24(%r8), %xmm0, %xmm0    /* p[j-1] : -56+32 */
    vandpd  %xmm15, %xmm0, %xmm0      /* xmm0 = d1 */

    /* d2 = |p[j+2] - p[j-2]| */
    vmovsd   144(%r8), %xmm1          /* p[j+2] : 112+32 */
    vsubsd   -80(%r8), %xmm1, %xmm1   /* p[j-2] : -112+32 */
    vandpd  %xmm15, %xmm1, %xmm1      /* xmm1 = d2 */

    /* beta = d1 / max(d2, 1e-99) */
    vmaxsd  %xmm10, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm1       /* xmm1 = beta */

    /* f = max(0, min(1, (0.85 - beta)*10)) */
    vsubsd  %xmm1, %xmm11, %xmm1
    vmulsd  %xmm12, %xmm1, %xmm1
    vminsd  %xmm8, %xmm1, %xmm1
    vmaxsd  %xmm9, %xmm1, %xmm1       /* xmm1 = f */

    /* velocity test: u[j+1] < u[j-1] ? */
    vmovsd   64(%r8), %xmm2           /* u[j+1] : 56+8 */
    vmovsd  -48(%r8), %xmm3           /* u[j-1] : -56+8 */

    /* z = d1 / (gamma[j] * p[j]) */
    vmovsd   40(%r8), %xmm4           /* gamma[j] */
    vmulsd   32(%r8), %xmm4, %xmm4    /* gamma[j]*p[j] */
    vdivsd  %xmm4, %xmm0, %xmm0       /* xmm0 = z */

    /* g = min(1, (0.75 - z)*2) ; f2 = max(f, g) */
    vsubsd  %xmm0, %xmm13, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vminsd  %xmm8, %xmm0, %xmm0
    vmaxsd  %xmm1, %xmm0, %xmm0       /* xmm0 = candidate when u drops */

    /* select: u[j+1] < u[j-1] -> xmm0 , else -> 1.0
       mask = (u[j+1] < u[j-1]) ? all ones : zero  */
    vcmpltsd %xmm3, %xmm2, %xmm2
    vblendvpd %xmm2, %xmm0, %xmm8, \dst
.endm

spark_flattening:
    testq   %rdi, %rdi
    jle     .Lret

    vmovsd  .LCone(%rip),  %xmm8
    vxorpd  %xmm9,  %xmm9, %xmm9
    vmovsd  .LCtiny(%rip), %xmm10
    vmovsd  .LCb0(%rip),   %xmm11
    vmovsd  .LCbs(%rip),   %xmm12
    vmovsd  .LCz0(%rip),   %xmm13
    vmovsd  .LCzs(%rip),   %xmm14
    vmovsd  .LCabs(%rip),  %xmm15

    /* r8 = base of cell -1 = q + 56*2 = q + 112 */
    leaq    112(%rsi), %r8
    FLAT    %xmm6                     /* xmm6 = f(-1) */
    addq    $56, %r8                  /* cell 0 */
    FLAT    %xmm7                     /* xmm7 = f(0)  */
    addq    $56, %r8                  /* cell 1 */

    xorq    %rcx, %rcx                /* i = 0 */

.Lloop:
    FLAT    %xmm5                     /* xmm5 = f(i+1) */
    vminsd  %xmm7, %xmm6, %xmm1       /* min(f(i-1), f(i)) */
    vminsd  %xmm5, %xmm1, %xmm1       /* min with f(i+1) */
    vmovsd  %xmm1, (%rdx,%rcx,8)

    vmovapd %xmm7, %xmm6              /* shift window */
    vmovapd %xmm5, %xmm7
    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Lret:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 8
.LCone:  .double 1.0
.LCtiny: .double 1e-99
.LCb0:   .double 0.85
.LCbs:   .double 10.0
.LCz0:   .double 0.75
.LCzs:   .double 2.0
.LCabs:  .quad   0x7fffffffffffffff
