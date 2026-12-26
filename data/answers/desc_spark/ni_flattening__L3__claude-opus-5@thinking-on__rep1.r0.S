/* ni_flattening: x86-64 (SysV) implementation
 *
 *   void ni_flattening(long n, const double *q, double *flat)
 *
 *   rdi = n, rsi = q (points at cell -2), rdx = flat
 *
 * Cell i, variable v  ->  q[7*(i+2)+v]   (7 doubles = 56 bytes per cell)
 *   v: 0=rho 1=u 2=v 3=w 4=p 5=gamma 6=eint
 *
 * With  rsi' = q + 56*i + 32  (= &p(i-2)) we have
 *   p(i-2) = [rsi'      ]      u(i)   = [rsi'+ 88]
 *   p(i-1) = [rsi'+  56 ]      p(i)   = [rsi'+112]
 *   p(i+1) = [rsi'+ 168 ]      gam(i) = [rsi'+120]
 *   p(i+2) = [rsi'+ 224 ]      u(i+1) = [rsi'+144]
 */

    .section .rodata
    .align 16
.Lc_tiny:   .double 1e-99
.Lc_one:    .double 1.0
.Lc_p85:    .double 0.85
.Lc_ten:    .double 10.0            /* 1/0.10 */
.Lc_p75:    .double 0.75
.Lc_two:    .double 2.0             /* 1/0.50 */
.Lc_abs:    .quad   0x7fffffffffffffff

    .text
    .globl ni_flattening
    .type  ni_flattening, @function
ni_flattening:
    testq       %rdi, %rdi
    jle         .Lret

    /* load constants */
    vmovsd      .Lc_tiny(%rip), %xmm8       /* 1e-99      */
    vmovsd      .Lc_one(%rip),  %xmm9       /* 1.0        */
    vmovsd      .Lc_p85(%rip),  %xmm10      /* 0.85       */
    vmovsd      .Lc_ten(%rip),  %xmm11      /* 10.0       */
    vmovsd      .Lc_p75(%rip),  %xmm12      /* 0.75       */
    vmovsd      .Lc_two(%rip),  %xmm13      /* 2.0        */
    vmovsd      .Lc_abs(%rip),  %xmm14      /* |.| mask   */
    vxorpd      %xmm15, %xmm15, %xmm15      /* 0.0        */

    addq        $32, %rsi                   /* rsi -> &p(-2) */
    xorl        %ecx, %ecx                  /* i = 0 */

    .align 16
.Lloop:
    /* d = |p(i+1) - p(i-1)| */
    vmovsd      168(%rsi), %xmm0
    vsubsd      56(%rsi), %xmm0, %xmm0
    vandpd      %xmm14, %xmm0, %xmm0            /* xmm0 = d */

    /* denom = max(|p(i+2) - p(i-2)|, 1e-99) ; b = d/denom */
    vmovsd      224(%rsi), %xmm1
    vsubsd      (%rsi), %xmm1, %xmm1
    vandpd      %xmm14, %xmm1, %xmm1
    vmaxsd      %xmm8, %xmm1, %xmm1
    vdivsd      %xmm1, %xmm0, %xmm2             /* xmm2 = b */

    /* z = d / (gamma(i) * p(i)) */
    vmovsd      120(%rsi), %xmm3
    vmulsd      112(%rsi), %xmm3, %xmm3
    vdivsd      %xmm3, %xmm0, %xmm4             /* xmm4 = z */

    /* t1 = clamp((0.85 - b)/0.10, 0, 1) */
    vsubsd      %xmm2, %xmm10, %xmm5
    vmulsd      %xmm11, %xmm5, %xmm5
    vmaxsd      %xmm15, %xmm5, %xmm5
    vminsd      %xmm9, %xmm5, %xmm5             /* xmm5 = t1 */

    /* t2 = min((0.75 - z)/0.50, 1) */
    vsubsd      %xmm4, %xmm12, %xmm6
    vmulsd      %xmm13, %xmm6, %xmm6
    vminsd      %xmm9, %xmm6, %xmm6             /* xmm6 = t2 */

    /* t = min(max(t1, t2), 1) */
    vmaxsd      %xmm6, %xmm5, %xmm5
    vminsd      %xmm9, %xmm5, %xmm5

    /* flat[i] = (u(i+1) < u(i)) ? t : 1.0 */
    vmovsd      144(%rsi), %xmm7                /* u(i+1) */
    vcmpltsd    88(%rsi), %xmm7, %xmm7          /* u(i+1) < u(i) */
    vblendvpd   %xmm7, %xmm5, %xmm9, %xmm0
    vmovsd      %xmm0, (%rdx,%rcx,8)

    addq        $56, %rsi
    incq        %rcx
    cmpq        %rdi, %rcx
    jb          .Lloop

.Lret:
    ret
    .size ni_flattening, .-ni_flattening

    .section .note.GNU-stack,"",@progbits
