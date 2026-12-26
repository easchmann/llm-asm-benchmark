    .section .rodata
    .align 16
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.LC_one:    .double 1.0
.LC_tiny:   .double 1e-99
.LC_085:    .double 0.85
.LC_i010:   .double 10.0            /* 1.0/(0.85-0.75) */
.LC_075:    .double 0.75
.LC_i050:   .double 2.0             /* 1.0/(0.75-0.25) */

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

/* ------------------------------------------------------------------
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * Element v of cell i lives at byte offset 56*(i+3) + 8*v from q.
 *
 * f(ii) depends only on ii, and flat[i] = min(1.0, f(i-1), f(i), f(i+1)),
 * so each f is evaluated exactly once and carried in a 3-wide sliding
 * window.  ii runs from -1 to n; the deepest pressure access is
 * Q(ii+2) = Q(n+2) and the shallowest is Q(ii-2) = Q(-3), both inside
 * the guard cells.
 *
 * Constant registers:
 *   xmm8  = 1.0       xmm9  = 1e-99     xmm10 = 0.85
 *   xmm11 = 10.0      xmm12 = 0.75      xmm13 = 2.0
 *   xmm14 = abs mask  xmm15 = 0.0
 *
 * min/max operand order mirrors the C ternaries exactly, so NaN
 * behaviour matches as well:
 *   vminsd a, b, d  ->  d = (b < a) ? b : a
 *   vmaxsd a, b, d  ->  d = (b > a) ? b : a
 * ------------------------------------------------------------------ */

/* FBODY ptr, dst : compute f(ii) into dst, where ptr = &Q(ii,DENS).
 * Byte offsets relative to ptr:
 *   Q(ii-2,PRES) = -112+32 = -80     Q(ii-1,PRES) = -56+32 = -24
 *   Q(ii+1,PRES) =  +56+32 =  88     Q(ii+2,PRES) = 112+32 = 144
 *   Q(ii,PRES)   =             32    Q(ii,GAMC)   =           40
 *   Q(ii-1,VELX) =  -56+8  = -48     Q(ii+1,VELX) =  +56+8 =  64
 * Clobbers xmm0-xmm4.
 */
.macro FBODY ptr, dst
    vmovsd   88(\ptr), %xmm0
    vsubsd   -24(\ptr), %xmm0, %xmm0      /* dp  = P(ii+1) - P(ii-1) */
    vmovsd   144(\ptr), %xmm1
    vsubsd   -80(\ptr), %xmm1, %xmm1      /* dp2 = P(ii+2) - P(ii-2) */
    vandpd   %xmm14, %xmm0, %xmm0         /* ad  = |dp|  */
    vandpd   %xmm14, %xmm1, %xmm1         /* ad2 = |dp2| */

    vmaxsd   %xmm9, %xmm1, %xmm1          /* den = (ad2 > 1e-99) ? ad2 : 1e-99 */
    vdivsd   %xmm1, %xmm0, %xmm2          /* beta = ad / den */

    vmovsd   40(\ptr), %xmm3              /* gamc */
    vmulsd   32(\ptr), %xmm3, %xmm3       /* gamc * pres */
    vdivsd   %xmm3, %xmm0, %xmm3          /* z = ad / (gamc*pres) */

    vsubsd   %xmm2, %xmm10, %xmm2         /* 0.85 - beta */
    vmulsd   %xmm11, %xmm2, %xmm2         /* / (0.85-0.75) */
    vminsd   %xmm8, %xmm2, %xmm2          /* f = (f < 1.0) ? f : 1.0 */
    vmaxsd   %xmm15, %xmm2, %xmm2         /* f = (f > 0.0) ? f : 0.0 */

    vsubsd   %xmm3, %xmm12, %xmm3         /* 0.75 - z */
    vmulsd   %xmm13, %xmm3, %xmm3         /* / (0.75-0.25) */
    vminsd   %xmm8, %xmm3, %xmm3          /* fz = (fz < 1.0) ? fz : 1.0 */
    vmaxsd   %xmm3, %xmm2, %xmm3          /* f  = (f > fz) ? f : fz */

    vmovsd   64(\ptr), %xmm4              /* Q(ii+1,VELX) */
    vmovsd   -48(\ptr), %xmm1             /* Q(ii-1,VELX) */
    vcmpltsd %xmm1, %xmm4, %xmm4          /* mask = velx(ii+1) < velx(ii-1) */
    vblendvpd %xmm4, %xmm3, %xmm8, \dst   /* mask ? f : 1.0 */
.endm

spark_flattening:
    .cfi_startproc
    vmovsd   .LC_one(%rip),  %xmm8
    vmovsd   .LC_tiny(%rip), %xmm9
    vmovsd   .LC_085(%rip),  %xmm10
    vmovsd   .LC_i010(%rip), %xmm11
    vmovsd   .LC_075(%rip),  %xmm12
    vmovsd   .LC_i050(%rip), %xmm13
    vmovapd  .LC_absmask(%rip), %xmm14
    vxorpd   %xmm15, %xmm15, %xmm15

    /* rcx = &Q(-1,DENS) = q + 56*(-1+3) = q + 112 */
    leaq     112(%rsi), %rcx

    FBODY    %rcx, %xmm5                  /* xmm5 = f(-1) */
    addq     $56, %rcx                    /* -> &Q(0,DENS) */
    FBODY    %rcx, %xmm6                  /* xmm6 = f(0) */
    addq     $56, %rcx                    /* -> &Q(1,DENS) */

    xorl     %eax, %eax                   /* i = 0 */

.Lloop:
    FBODY    %rcx, %xmm7                  /* xmm7 = f(i+1) */

    vminsd   %xmm5, %xmm8, %xmm0          /* m = (1.0 < f(i-1)) ? 1.0 : f(i-1) */
    vminsd   %xmm6, %xmm0, %xmm0          /* m = (m < f(i))     ? m   : f(i)   */
    vminsd   %xmm7, %xmm0, %xmm0          /* m = (m < f(i+1))   ? m   : f(i+1) */
    vmovsd   %xmm0, (%rdx,%rax,8)

    vmovapd  %xmm6, %xmm5                 /* slide the window */
    vmovapd  %xmm7, %xmm6

    addq     $56, %rcx
    addq     $1, %rax
    cmpq     %rdi, %rax
    jl       .Lloop

    ret
    .cfi_endproc
    .size    spark_flattening, .-spark_flattening

    .section .note.GNU-stack,"",@progbits
