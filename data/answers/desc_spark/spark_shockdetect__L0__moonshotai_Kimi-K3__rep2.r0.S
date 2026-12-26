/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * Cell layout: 7 doubles per cell; Q(i,v) = q[7*(i+1)+v].
 * r8 runs over q + 56*i, i.e. the start of cell i-1's data.
 * Offsets from r8 (cell i-1 base):
 *   cell i-1: DENS 0, VELX 8, PRES 32, GAMC 40
 *   cell i  : DENS 56, VELX 64, PRES 88, GAMC 96
 *   cell i+1: DENS 112, VELX 120, PRES 144, GAMC 152
 */
    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
spark_shockdetect:
    vmovsd  .LC_half(%rip), %xmm13      /* 0.5 */
    vmovsd  .LC_tenth(%rip), %xmm14     /* 0.1 */
    vmovsd  .LC_abs(%rip), %xmm15       /* 0x7fff...  fabs mask */
    vmovsd  .LC_sign(%rip), %xmm12      /* 0x8000...  negate mask */
    xor     %ecx, %ecx                  /* i = 0 */
    mov     %rsi, %r8                   /* r8 = &Q(i-1, DENS) for i = 0 */

    .p2align 4
.Lloop:
    /* clamped densities: max(tiny, r)  ==  r > tiny ? r : tiny */
    vmovapd %xmm0, %xmm8
    vmaxsd  (%r8), %xmm8, %xmm8         /* cell i-1 */
    vmovapd %xmm0, %xmm9
    vmaxsd  56(%r8), %xmm9, %xmm9       /* cell i   */
    vmovapd %xmm0, %xmm10
    vmaxsd  112(%r8), %xmm10, %xmm10    /* cell i+1 */

    /* pressures */
    vmovsd  32(%r8), %xmm1              /* p_{i-1} */
    vmovsd  88(%r8), %xmm2              /* p_i     */
    vmovsd  144(%r8), %xmm3             /* p_{i+1} */

    /* sound speeds c = sqrt(gamc * pres / max(dens, tiny)) */
    vmulsd  40(%r8), %xmm1, %xmm4
    vdivsd  %xmm8, %xmm4, %xmm4
    vsqrtsd %xmm4, %xmm4, %xmm4         /* c_{i-1} */

    vmulsd  96(%r8), %xmm2, %xmm5
    vdivsd  %xmm9, %xmm5, %xmm5
    vsqrtsd %xmm5, %xmm5, %xmm5         /* c_i */

    vmulsd  152(%r8), %xmm3, %xmm6
    vdivsd  %xmm10, %xmm6, %xmm6
    vsqrtsd %xmm6, %xmm6, %xmm6         /* c_{i+1} */

    /* minc = min(c_{i-1}, c_i, c_{i+1}) */
    vminsd  %xmm5, %xmm4, %xmm4
    vminsd  %xmm6, %xmm4, %xmm4

    /* minp = min(p_{i-1}, p_i, p_{i+1}) */
    vminsd  %xmm2, %xmm1, %xmm1
    vminsd  %xmm3, %xmm1, %xmm1

    /* divv = 0.5 * (vx_{i+1} - vx_{i-1}) */
    vmovsd  120(%r8), %xmm7
    vsubsd  8(%r8), %xmm7, %xmm7
    vmulsd  %xmm13, %xmm7, %xmm7

    /* gradp = |0.5 * (p_{i+1} - p_{i-1})| */
    vmovsd  144(%r8), %xmm5
    vsubsd  32(%r8), %xmm5, %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5
    vandpd  %xmm15, %xmm5, %xmm5

    /* cond1: gradp >= 0.5 * minp            -> mask in xmm1 */
    vmulsd  %xmm13, %xmm1, %xmm1
    vcmpsd  $13, %xmm1, %xmm5, %xmm1    /* GE_OS */

    /* cond2: -(0.1 * minc) >= divv          -> mask in xmm4 */
    vmulsd  %xmm14, %xmm4, %xmm4
    vxorpd  %xmm12, %xmm4, %xmm4
    vcmpsd  $13, %xmm7, %xmm4, %xmm4    /* GE_OS */

    /* shock[i] = (long)(cond1 && cond2) */
    vpand   %xmm4, %xmm1, %xmm1
    vmovq   %xmm1, %rax
    andq    $1, %rax
    movq    %rax, (%rdx,%rcx,8)

    add     $56, %r8
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lloop
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 8
.LC_half:  .double 0.5
.LC_tenth: .double 0.1
.LC_abs:   .quad   0x7fffffffffffffff
.LC_sign:  .quad   0x8000000000000000

    .section .note.GNU-stack,"",@progbits
