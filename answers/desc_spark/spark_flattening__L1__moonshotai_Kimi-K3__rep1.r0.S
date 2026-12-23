    .text
    .p2align 4
    .globl spark_flattening
    .type  spark_flattening, @function

/*
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * F(j) depends only on the neighborhood of cell j, and
 * flat[i] = min(F(i-1), F(i), F(i+1)), so F is evaluated once
 * per cell (j = -1 .. n) using a sliding window of 3 values.
 *
 * Cell j base = q + 56*(j+3).  Register %rax holds that pointer.
 * Offsets relative to cell-j base %rax:
 *   p[j-2] : -80    p[j-1] : -24    p[j] : +32
 *   p[j+1] : +88    p[j+2] : +144   gamma[j] : +40
 *   u[j-1] : -48    u[j+1] : +64
 *
 * Constants:
 *   xmm7  = 0x7fffffffffffffff (fabs mask)
 *   xmm8  = 1e-99
 *   xmm9  = 0.85
 *   xmm10 = 0.85 - 0.75 (computed in double precision, as C does)
 *   xmm11 = 0.75
 *   xmm12 = 2.0     (multiplication by 2 == division by 0.5, exact)
 *   xmm13 = 1.0
 *   xmm14 = F(j-2), xmm15 = F(j-1) (sliding window)
 */

    /* Compute F(j) for cell pointer %rax, result in \dst.
       Clobbers xmm0-xmm6. */
.macro FLATTEN dst
    vmovsd    88(%rax), %xmm0         /* p[j+1]                  */
    vsubsd   -24(%rax), %xmm0, %xmm0  /* p[j+1] - p[j-1]         */
    vandpd    %xmm7, %xmm0, %xmm0     /* d1 = |p[j+1]-p[j-1]|    */
    vmovsd   144(%rax), %xmm1         /* p[j+2]                  */
    vsubsd   -80(%rax), %xmm1, %xmm1  /* p[j+2] - p[j-2]         */
    vandpd    %xmm7, %xmm1, %xmm1     /* d2                      */
    vmaxsd    %xmm8, %xmm1, %xmm1     /* max(d2, 1e-99)          */
    vdivsd    %xmm1, %xmm0, %xmm2     /* beta = d1 / denom       */
    vmovapd   %xmm9, %xmm3
    vsubsd    %xmm2, %xmm3, %xmm3     /* 0.85 - beta             */
    vdivsd    %xmm10, %xmm3, %xmm3    /* / (0.85 - 0.75)         */
    vxorpd    %xmm4, %xmm4, %xmm4
    vmaxsd    %xmm4, %xmm3, %xmm3     /* max(0, t)               */
    vminsd    %xmm13, %xmm3, %xmm3    /* f = min(1, t)           */
    vmovsd    40(%rax), %xmm1         /* gamma[j]                */
    vmulsd    32(%rax), %xmm1, %xmm1  /* gamma[j] * p[j]         */
    vdivsd    %xmm1, %xmm0, %xmm5     /* z = d1 / (gamma*p)      */
    vmovapd   %xmm11, %xmm1
    vsubsd    %xmm5, %xmm1, %xmm1     /* 0.75 - z                */
    vmulsd    %xmm12, %xmm1, %xmm1    /* / (0.75 - 0.25) = *2    */
    vmaxsd    %xmm4, %xmm1, %xmm1     /* max(0, t2)              */
    vminsd    %xmm13, %xmm1, %xmm1    /* c = min(1, t2)          */
    vmovsd    64(%rax), %xmm6         /* u[j+1]                  */
    vcmpltsd -48(%rax), %xmm6, %xmm2  /* mask = u[j+1] < u[j-1]  */
    vmaxsd    %xmm1, %xmm3, %xmm5     /* max(f, c)               */
    vblendvpd %xmm2, %xmm5, %xmm13, \dst  /* mask ? max(f,c) : 1 */
.endm

spark_flattening:
    movq    %rdi, %r8                 /* n                       */
    vmovsd  .LCeps(%rip), %xmm8       /* 1e-99                   */
    vmovsd  .LC085(%rip), %xmm9       /* 0.85                    */
    vmovsd  .LC075(%rip), %xmm11      /* 0.75                    */
    vmovsd  .LC2(%rip),   %xmm12      /* 2.0                     */
    vmovsd  .LC1(%rip),   %xmm13      /* 1.0                     */
    vmovsd  .LCabs(%rip), %xmm7       /* fabs mask               */
    vmovapd %xmm9, %xmm10
    vsubsd  %xmm11, %xmm10, %xmm10    /* 0.85 - 0.75 as a double */

    leaq    112(%rsi), %rax           /* base of cell j = -1     */
    FLATTEN %xmm14                    /* F(-1)                   */
    addq    $56, %rax
    FLATTEN %xmm15                    /* F(0)                    */
    addq    $56, %rax                 /* now base of cell j = 1  */

    xorl    %ecx, %ecx                /* i = 0                   */
.Lloop:
    cmpq    %r8, %rcx
    jge     .Ldone
    FLATTEN %xmm6                     /* F(i+1)                  */
    vminsd  %xmm15, %xmm14, %xmm0
    vminsd  %xmm6, %xmm0, %xmm0       /* m = min(F(i-1),F(i),F(i+1)) */
    vmovsd  %xmm0, (%rdx,%rcx,8)      /* flat[i] = m             */
    vmovapd %xmm15, %xmm14            /* slide window            */
    vmovapd %xmm6, %xmm15
    addq    $56, %rax
    incq    %rcx
    jmp     .Lloop
.Ldone:
    vzeroupper
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 3
.LCeps: .double 1e-99
.LC085: .double 0.85
.LC075: .double 0.75
.LC2:   .double 2.0
.LC1:   .double 1.0
.LCabs: .quad 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
