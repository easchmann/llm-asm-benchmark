/*
 * spark_flattening.S — flattening coefficients for a PPM-style solver.
 *
 *   void spark_flattening(long n, const double *q, double *flat)
 *
 * q holds 7 doubles per cell for cells -3 .. n+2 (density, velx, vely,
 * velz, pressure, gamma, rho_e); flat gets one coefficient per real cell.
 *
 * For every i: m = min over ii in {i-1, i, i+1} of
 *
 *      dp   = P(ii+1) - P(ii-1)
 *      dp2  = P(ii+2) - P(ii-2)
 *      beta = |dp| / max(|dp2|, 1e-99)
 *      z    = |dp| / (gamma(ii) * P(ii))
 *      f    = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1)
 *      if (velx(ii+1) < velx(ii-1))
 *          f = max(f, min((0.75 - z) / (0.75 - 0.25), 1))
 *      else
 *          f = 1
 *
 * The inner stencil (exactly 3 values of ii) is fully unrolled; each
 * pass is one macro expansion with the cell-relative byte displacements
 * of the 8 values it needs baked in.  Only AVX (128-bit) is used, IEEE
 * behaviour matches the C code exactly.  The velocity-decrease branch is
 * a pure bitwise select (and/andn/or), so no blend operand-order pitfall.
 *
 * GNU assembler, AT&T syntax, x86-64 System V (Linux).  No calls.
 */

        .text
        .globl  spark_flattening
        .type   spark_flattening,@function
        .align  16
spark_flattening:
        /* %rdi = n, %rsi = q, %rdx = flat                        */

        /*--- constant registers ---------------------------------
         *  xmm6  = running minimum m            (updated in loop)
         *  xmm8  = 1.0       xmm9  = 0.85     xmm10 = 0.85 - 0.75
         *  xmm11 = 0.75      xmm12 = 0.25     xmm13 = 0.0
         *  xmm14 = 1e-99     xmm15 = |x| bit mask
         *--------------------------------------------------------*/
        vpxor   %xmm13, %xmm13, %xmm13          /* xmm13 = 0.0        */
        vmovsd  .Lc_abs(%rip), %xmm15           /* |x| mask           */
        vmovsd  .Lc_one(%rip), %xmm8            /* 1.0                */
        vmovsd  .Lc_e85(%rip), %xmm9            /* 0.85               */
        vmovsd  .Lc_den(%rip), %xmm10           /* 0.85 - 0.75        */
        vmovsd  .Lc_e75(%rip), %xmm11           /* 0.75               */
        vmovsd  .Lc_e25(%rip), %xmm12           /* 0.25               */
        vmovsd  .Lc_tiny(%rip), %xmm14          /* 1e-99              */
        vmovsd  .Lc_one(%rip), %xmm6            /* m = 1.0            */

        xorl    %ecx, %ecx                      /* i = 0              */
        xorl    %r8d, %r8d                      /* 56*i in bytes      */

/* One stencil pass for a fixed ii; every offset is a byte displacement
 * relative to q + 56*i (i.e. the first double of cell i:
 *   PP1 = Q(ii+1,PRES)   PM1 = Q(ii-1,PRES)
 *   PP2 = Q(ii+2,PRES)   PM2 = Q(ii-2,PRES)
 *   GC  = Q(ii,GAMC)     P0  = Q(ii,PRES)
 *   VX1 = Q(ii+1,VELX)   VX0 = Q(ii-1,VELX)
 */
        .macro  BLK PP1, PM1, PP2, PM2, GC, P0, VX1, VX0
        vmovsd  \PP1(%rsi,%r8), %xmm0           /* P(ii+1)            */
        vmovsd  \PM1(%rsi,%r8), %xmm1           /* P(ii-1)            */
        vsubsd  %xmm1, %xmm0, %xmm0             /* dp = P(ii+1)-P(ii-1) */
        vmovsd  \PP2(%rsi,%r8), %xmm1           /* P(ii+2)            */
        vmovsd  \PM2(%rsi,%r8), %xmm2           /* P(ii-2)            */
        vsubsd  %xmm2, %xmm1, %xmm1             /* dp2 = P(ii+2)-P(ii-2) */
        vandpd  %xmm15, %xmm0, %xmm3            /* ad  = |dp|         */
        vandpd  %xmm15, %xmm1, %xmm4            /* ad2 = |dp2|        */
        vmaxsd  %xmm14, %xmm4, %xmm4            /* max(|dp2|, 1e-99)  */
        vdivsd  %xmm4, %xmm3, %xmm5             /* beta = ad / denom  */
        vsubsd  %xmm5, %xmm9, %xmm5             /* 0.85 - beta        */
        vdivsd  %xmm10, %xmm5, %xmm5            /* / (0.85-0.75)      */
        vminsd  %xmm8, %xmm5, %xmm5             /* f = min(f, 1)      */
        vmaxsd  %xmm13, %xmm5, %xmm5            /* f = max(f, 0)      */
        vmovsd  \GC(%rsi,%r8), %xmm2            /* gamma(ii)          */
        vmulsd  \P0(%rsi,%r8), %xmm2, %xmm2     /* gamma(ii)*P(ii)    */
        vdivsd  %xmm2, %xmm3, %xmm7             /* z = ad/(gamma*P)   */
        vsubsd  %xmm7, %xmm11, %xmm7            /* 0.75 - z           */
        vsubsd  %xmm12, %xmm11, %xmm2           /* 0.75 - 0.25        */
        vdivsd  %xmm2, %xmm7, %xmm7             /* (0.75-z)/(0.75-0.25) */
        vminsd  %xmm8, %xmm7, %xmm7             /* fz = min(fz, 1)    */
        vmovsd  \VX1(%rsi,%r8), %xmm0           /* velx(ii+1)         */
        vmovsd  \VX0(%rsi,%r8), %xmm1           /* velx(ii-1)         */
        vcmpltsd %xmm1, %xmm0, %xmm0            /* mask = velx(ii+1)<velx(ii-1)
                                                   all-ones if true, all-zero
                                                   if false (includ. unordered) */
        vmaxsd  %xmm7, %xmm5, %xmm1             /* max(f, fz)         */
        /* branchless select, no blend-convention ambiguity:
         *   xmm5 = mask ? max(f, fz) : 1.0                       */
        vandpd  %xmm1, %xmm0, %xmm3             /* mask & max(f,fz)   */
        vandnpd %xmm8, %xmm0, %xmm4             /* ~mask & 1.0        */
        vorpd   %xmm3, %xmm4, %xmm5             /* select             */
        vminsd  %xmm5, %xmm6, %xmm6             /* m = min(m, f)      */
        .endm

.Lloop:
        BLK     200,  88, 256,  32, 152, 144, 176,  64   /* ii = i-1 */
        BLK     256, 144, 312,  88, 208, 200, 232, 120   /* ii = i   */
        BLK     312, 200, 368, 144, 264, 256, 288, 176   /* ii = i+1 */

        vmovsd  %xmm6, (%rdx)                   /* flat[i] = m        */
        addq    $8, %rdx
        addq    $56, %r8                        /* q += 7 doubles     */
        addq    $1, %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop
        ret
.Lfe:
        .size   spark_flattening, .Lfe - spark_flattening

        .section .rodata
        .align  8
/* |x| mask: all bits set except the sign bit (bitwise AND -> absolute value) */
.Lc_abs:  .quad   0x7fffffffffffffff
.Lc_one:  .double 1.0
.Lc_e85:  .double 0.85
/* 0.85 - 0.75 as computed in double precision:
 * fl(0.85) = 0x1.b333333333333p-1, subtracting 0x1.8p-1 exactly gives
 * 0x1.9999999999998p-3 = 0.0999999999999999555910790149937438...        */
.Lc_den:  .quad   0x3fc9999999999998
.Lc_e75:  .double 0.75
.Lc_e25:  .double 0.25
.Lc_tiny: .double 1e-99
