/* ni_flattening: per-cell flattening coefficients (PPM style)
 *
 *   void ni_flattening(long n, const double *q, double *flat)
 *
 *   q: 7 doubles per cell (rho, u, v, w, p, gamma, eint), cells -2 .. n+1
 *      value v of cell i is q[7*(i+2)+v]   ->  byte offset 56*(i+2) + 8*v
 *   flat: n doubles, flat[i] for cell i
 *
 *   dp_i   = |p_{i+1} - p_{i-1}|
 *   b_i    = dp_i / max(1e-99, |p_{i+2} - p_{i-2}|)
 *   Z_i    = dp_i / (gamma_i * p_i)
 *   a_i    = max(0, min(1, (0.85 - b_i)/(0.85 - 0.75)))
 *   f_i    = (u_{i+1} < u_i) ? max(a_i, min(1, (0.75 - Z_i)/(0.75 - 0.25))) : 1
 *
 * Main loop: 4 cells per iteration (AVX/AVX2), scalar tail.
 *
 * System V AMD64: n = %rdi, q = %rsi, flat = %rdx
 */

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function

/* -------------------------------------------------------------------------
 * GRPLOAD off, P, G, U
 *
 * Gathers, for the four consecutive cells whose first field sits at
 * byte offset <off> relative to %rax:
 *      P = [p_c  , p_c+1  , p_c+2  , p_c+3  ]
 *      G = [g_c  , g_c+1  , g_c+2  , g_c+3  ]
 *      U = [u_c  , u_c+1  , u_c+2  , u_c+3  ]
 *
 * It exploits that (p,gamma) and (u,v) are pairs of adjacent doubles inside
 * a cell, so each cell needs only two 16-byte loads.
 * Uses %ymm6-%ymm10 as scratch.
 * ------------------------------------------------------------------------- */
.macro  GRPLOAD off, P, G, U
        /* (p,gamma) pairs: field 4 -> +32 inside the cell, stride 56 */
        vmovupd         \off+32(%rax), %xmm6
        vmovupd         \off+88(%rax), %xmm7
        vmovupd         \off+144(%rax), %xmm8
        vmovupd         \off+200(%rax), %xmm9
        vinsertf128     $1, %xmm7, %ymm6, %ymm6        /* [p0,g0,p1,g1] */
        vinsertf128     $1, %xmm9, %ymm8, %ymm8        /* [p2,g2,p3,g3] */
        vshufpd         $0x0, %ymm8, %ymm6, %ymm10     /* [p0,p2,p1,p3] */
        vpermpd         $0xD8, %ymm10, \P              /* [p0,p1,p2,p3] */
        vshufpd         $0xF, %ymm8, %ymm6, %ymm10     /* [g0,g2,g1,g3] */
        vpermpd         $0xD8, %ymm10, \G              /* [g0,g1,g2,g3] */
        /* (u,v) pairs: field 1 -> +8 inside the cell */
        vmovupd         \off+8(%rax), %xmm6
        vmovupd         \off+64(%rax), %xmm7
        vmovupd         \off+120(%rax), %xmm8
        vmovupd         \off+176(%rax), %xmm9
        vinsertf128     $1, %xmm7, %ymm6, %ymm6        /* [u0,v0,u1,v1] */
        vinsertf128     $1, %xmm9, %ymm8, %ymm8        /* [u2,v2,u3,v3] */
        vshufpd         $0x0, %ymm8, %ymm6, %ymm10     /* [u0,u2,u1,u3] */
        vpermpd         $0xD8, %ymm10, \U              /* [u0,u1,u2,u3] */
.endm

ni_flattening:
        testq   %rdi, %rdi
        jle     .Lret                   /* nothing to do (n >= 1 per spec) */

        movq    %rsi, %rax              /* %rax = q + 56*i, i = 0 */
        movq    %rdi, %r8               /* %r8  = cells remaining */

        cmpq    $4, %r8
        jb      .Lscalar

        /* group A = cells i-2 .. i+1 (relative offset 0) */
        GRPLOAD 0, %ymm0, %ymm1, %ymm2

        .p2align 4
.Lvec:
        /* group B = cells i+2 .. i+5 (relative offset 4*56 = 224) */
        GRPLOAD 224, %ymm3, %ymm4, %ymm5

        /* build the shifted windows for cells i .. i+3                   */
        vperm2f128 $0x21, %ymm3, %ymm0, %ymm6   /* p_i   .. p_i+3   */
        vshufpd   $5, %ymm6, %ymm0, %ymm7       /* p_i-1 .. p_i+2   */
        vshufpd   $5, %ymm3, %ymm6, %ymm8       /* p_i+1 .. p_i+4   */
        vperm2f128 $0x21, %ymm4, %ymm1, %ymm9   /* gamma_i .. +3    */
        vperm2f128 $0x21, %ymm5, %ymm2, %ymm10  /* u_i   .. u_i+3   */
        vshufpd   $5, %ymm5, %ymm10, %ymm11     /* u_i+1 .. u_i+4   */
        /* %ymm0 = p_i-2 .. p_i+1 , %ymm3 = p_i+2 .. p_i+5             */

        /* dp = |p_{i+1} - p_{i-1}| */
        vsubpd  %ymm7, %ymm8, %ymm12
        vandpd  .Labs(%rip), %ymm12, %ymm12

        /* denom = max(eta, |p_{i+2} - p_{i-2}|) */
        vsubpd  %ymm0, %ymm3, %ymm13
        vandpd  .Labs(%rip), %ymm13, %ymm13
        vmaxpd  .Leta(%rip), %ymm13, %ymm13

        vdivpd  %ymm13, %ymm12, %ymm14          /* b = dp/denom      */

        vmulpd  %ymm9, %ymm6, %ymm15            /* gamma_i * p_i     */
        vdivpd  %ymm15, %ymm12, %ymm15          /* Z = dp/(gamma p)  */

        /* a = max(0, min(1, (0.85 - b)/(0.85 - 0.75))) */
        vmovapd .Lc85(%rip), %ymm13
        vsubpd  %ymm14, %ymm13, %ymm13
        vdivpd  .Ld1(%rip), %ymm13, %ymm13
        vminpd  .Lone(%rip), %ymm13, %ymm13
        vmaxpd  .Lzero(%rip), %ymm13, %ymm13

        /* t = min(1, (0.75 - Z)/0.5) ; f1 = max(a, t) */
        vmovapd .Lc75(%rip), %ymm14
        vsubpd  %ymm15, %ymm14, %ymm14
        vmulpd  .Ltwo(%rip), %ymm14, %ymm14     /* /(0.75-0.25) == *2 */
        vminpd  .Lone(%rip), %ymm14, %ymm14
        vmaxpd  %ymm13, %ymm14, %ymm14

        /* f = (u_{i+1} < u_i) ? f1 : 1 */
        vcmpltpd %ymm10, %ymm11, %ymm15
        vmovapd .Lone(%rip), %ymm13
        vblendvpd %ymm15, %ymm14, %ymm13, %ymm12

        vmovupd %ymm12, (%rdx)

        addq    $224, %rax                      /* advance 4 cells    */
        addq    $32, %rdx
        subq    $4, %r8
        cmpq    $4, %r8
        jb      .Lvdone
        /* group B becomes group A of the next block */
        vmovapd %ymm3, %ymm0
        vmovapd %ymm4, %ymm1
        vmovapd %ymm5, %ymm2
        jmp     .Lvec

.Lvdone:
        vzeroupper
        testq   %r8, %r8
        je      .Lret

/* ---------------------------- scalar remainder --------------------------- */
.Lscalar:
        .p2align 4
.Lsloop:
        /* dp = |p_{i+1} - p_{i-1}| */
        vmovsd   200(%rax), %xmm0
        vsubsd   88(%rax), %xmm0, %xmm0
        vandpd   .Labs(%rip), %xmm0, %xmm0
        /* denom = max(eta, |p_{i+2} - p_{i-2}|) */
        vmovsd   256(%rax), %xmm1
        vsubsd   32(%rax), %xmm1, %xmm1
        vandpd   .Labs(%rip), %xmm1, %xmm1
        vmaxsd   .Leta(%rip), %xmm1, %xmm1
        vdivsd   %xmm1, %xmm0, %xmm2            /* b */
        /* Z = dp/(gamma_i * p_i) */
        vmovsd   152(%rax), %xmm3
        vmulsd   144(%rax), %xmm3, %xmm3
        vdivsd   %xmm3, %xmm0, %xmm3            /* Z */
        /* a */
        vmovsd   .Lc85(%rip), %xmm4
        vsubsd   %xmm2, %xmm4, %xmm4
        vdivsd   .Ld1(%rip), %xmm4, %xmm4
        vminsd   .Lone(%rip), %xmm4, %xmm4
        vmaxsd   .Lzero(%rip), %xmm4, %xmm4
        /* f1 = max(a, min(1,(0.75-Z)/0.5)) */
        vmovsd   .Lc75(%rip), %xmm5
        vsubsd   %xmm3, %xmm5, %xmm5
        vmulsd   .Ltwo(%rip), %xmm5, %xmm5
        vminsd   .Lone(%rip), %xmm5, %xmm5
        vmaxsd   %xmm4, %xmm5, %xmm5
        /* select on u_{i+1} < u_i */
        vmovsd   176(%rax), %xmm6
        vcmpltsd 120(%rax), %xmm6, %xmm6
        vmovsd   .Lone(%rip), %xmm7
        vblendvpd %xmm6, %xmm5, %xmm7, %xmm5
        vmovsd   %xmm5, (%rdx)

        addq     $56, %rax
        addq     $8, %rdx
        decq     %r8
        jnz      .Lsloop

.Lret:
        vzeroupper
        ret
        .size   ni_flattening, .-ni_flattening

/* ------------------------------- constants ------------------------------- */
        .section .rodata
        .align  32
.Labs:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Leta:
        .double 1e-99, 1e-99, 1e-99, 1e-99
.Lc85:
        .double 0.85, 0.85, 0.85, 0.85
.Lc75:
        .double 0.75, 0.75, 0.75, 0.75
.Ld1:   /* 0.85 - 0.75 evaluated in double precision (exact subtraction):
           0x3FB9999999999998 == 0.1 - 2ulp, not the literal 0.1        */
        .quad   0x3fb9999999999998, 0x3fb9999999999998
        .quad   0x3fb9999999999998, 0x3fb9999999999998
.Lone:
        .double 1.0, 1.0, 1.0, 1.0
.Ltwo:
        .double 2.0, 2.0, 2.0, 2.0
.Lzero:
        .double 0.0, 0.0, 0.0, 0.0

        .section .note.GNU-stack,"",@progbits
