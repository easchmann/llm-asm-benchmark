    .text
    .globl spark_flattening
    .type spark_flattening, @function

/*
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * Cell i, variable v  ->  q[7*(i+3)+v]  ->  byte offset 56*(i+3) + 8*v
 *   v=1 : x-velocity   (+8)
 *   v=4 : pressure     (+32)
 *   v=5 : gamma        (+40)
 *
 * For cell i we touch j = i-1 .. i+1 and, inside, p[j-2] .. p[j+2],
 * i.e. cells i-3 .. i+3, all within the guarded range [-3, n+2].
 */
spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    addq    $168, %rsi                      /* rsi = &cell 0 (q + 56*3) */
    xorq    %rcx, %rcx                      /* i = 0 */

    vmovsd  .Lone(%rip),   %xmm8            /* 1.0                      */
    vmovsd  .Ltiny(%rip),  %xmm9            /* 1e-99                    */
    vmovsd  .Lb85(%rip),   %xmm10           /* 0.85                     */
    vmovsd  .Lden1(%rip),  %xmm11           /* 0.85 - 0.75              */
    vmovsd  .Lb75(%rip),   %xmm12           /* 0.75                     */
    vmovsd  .Ltwo(%rip),   %xmm13           /* 2.0 == 1/(0.75-0.25)     */
    vxorpd  %xmm14, %xmm14, %xmm14          /* 0.0                      */
    vmovapd .Labs(%rip),   %xmm15           /* |x| mask                 */

.Lloop_i:
    imulq   $56, %rcx, %r8
    addq    %rsi, %r8                       /* r8 = &cell i             */

    vmovapd %xmm8, %xmm7                    /* m = 1.0                  */

    movq    $-1, %r9                        /* k = -1, 0, 1 ; j = i + k */
.Lloop_j:
    imulq   $56, %r9, %r10
    addq    %r8, %r10                       /* r10 = &cell j            */

    /* d1 = |p[j+1] - p[j-1]| */
    vmovsd   88(%r10), %xmm0                /*  56+32  */
    vsubsd  -24(%r10), %xmm0, %xmm0         /* -56+32  */
    vandpd  %xmm15, %xmm0, %xmm0            /* d1 */

    /* d2 = |p[j+2] - p[j-2]| */
    vmovsd   144(%r10), %xmm1               /*  112+32 */
    vsubsd  -80(%r10), %xmm1, %xmm1         /* -112+32 */
    vandpd  %xmm15, %xmm1, %xmm1            /* d2 */

    /* beta = d1 / max(d2, 1e-99) */
    vmaxsd  %xmm9, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2             /* beta */

    /* f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75))) */
    vsubsd  %xmm2, %xmm10, %xmm2
    vdivsd  %xmm11, %xmm2, %xmm2
    vminsd  %xmm8, %xmm2, %xmm2
    vmaxsd  %xmm14, %xmm2, %xmm2            /* f */

    /* candidate = max(f, min(1, (0.75 - z) / (0.75 - 0.25))),
       z = d1 / (gamma[j] * p[j])  -- gamma*p > 0, always safe      */
    vmovsd  40(%r10), %xmm5                 /* gamma[j] */
    vmulsd  32(%r10), %xmm5, %xmm5          /* gamma[j]*p[j] */
    vdivsd  %xmm5, %xmm0, %xmm5             /* z */
    vsubsd  %xmm5, %xmm12, %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5            /* * 2.0  == / 0.5 */
    vminsd  %xmm8, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm2, %xmm2

    /* f = (u[j+1] < u[j-1]) ? candidate : 1.0 */
    vmovsd   64(%r10), %xmm3                /*  56+8 : u[j+1] */
    vmovsd  -48(%r10), %xmm4                /* -56+8 : u[j-1] */
    vcmpltsd %xmm4, %xmm3, %xmm6
    vblendvpd %xmm6, %xmm2, %xmm8, %xmm2

    /* m = min(m, f) */
    vminsd  %xmm2, %xmm7, %xmm7

    incq    %r9
    cmpq    $2, %r9
    jl      .Lloop_j

    vmovsd  %xmm7, (%rdx, %rcx, 8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop_i

.Ldone:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.Labs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lone:
    .double 1.0
.Ltiny:
    .double 1e-99
.Lb85:
    .double 0.85
.Lden1:
    .double 0.09999999999999998   /* exactly 0.85 - 0.75 in binary64 */
.Lb75:
    .double 0.75
.Ltwo:
    .double 2.0

    .section .note.GNU-stack,"",@progbits
