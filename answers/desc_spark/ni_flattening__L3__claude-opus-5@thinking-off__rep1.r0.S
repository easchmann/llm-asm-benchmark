    .text
    .globl ni_flattening
    .type ni_flattening, @function

/* void ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * q[7*(i+2)+v] : cell i, component v
 *   v=1 : x-velocity
 *   v=4 : pressure
 *   v=5 : gamma
 *
 * For cell i (0 <= i < n):
 *   d   = |p[i+1] - p[i-1]|
 *   den = max(|p[i+2] - p[i-2]|, 1e-99)
 *   b   = d / den
 *   z   = d / (gamma[i] * p[i])
 *   if (u[i+1] < u[i])
 *       t1 = clamp((0.85 - b)/0.10, 0, 1)
 *       t2 = min((0.75 - z)/0.50, 1)
 *       flat[i] = min(max(t1, t2), 1)
 *   else
 *       flat[i] = 1
 */

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    /* rsi currently points at cell -2 (q[0]).
       Set rax = &q[7*(i+2)] for i = 0, i.e. cell 0 = q + 2*56 = q + 112. */
    leaq    112(%rsi), %rax

    vmovsd  .LC_p85(%rip), %xmm8        /* 0.85    */
    vmovsd  .LC_i10(%rip), %xmm9        /* 1/0.10  */
    vmovsd  .LC_p75(%rip), %xmm10       /* 0.75    */
    vmovsd  .LC_i50(%rip), %xmm11       /* 1/0.50  */
    vmovsd  .LC_one(%rip), %xmm12       /* 1.0     */
    vmovsd  .LC_tiny(%rip), %xmm13      /* 1e-99   */
    vxorpd  %xmm14, %xmm14, %xmm14      /* 0.0     */
    vmovsd  .LC_absm(%rip), %xmm15      /* 0x7fff...  abs mask */

    xorl    %ecx, %ecx                  /* i = 0 */

.Lloop:
    /* ---- d = |p[i+1] - p[i-1]| ---- */
    vmovsd  88(%rax), %xmm0             /* p[i+1] : +56+32 */
    vsubsd  -24(%rax), %xmm0, %xmm0     /* p[i-1] : -56+32 */
    vandpd  %xmm15, %xmm0, %xmm0        /* d */

    /* ---- den = max(|p[i+2] - p[i-2]|, 1e-99) ---- */
    vmovsd  144(%rax), %xmm1            /* p[i+2] : +112+32 */
    vsubsd  -80(%rax), %xmm1, %xmm1     /* p[i-2] : -112+32 */
    vandpd  %xmm15, %xmm1, %xmm1
    vmaxsd  %xmm13, %xmm1, %xmm1        /* den */

    /* ---- b = d / den ---- */
    vdivsd  %xmm1, %xmm0, %xmm2         /* b */

    /* ---- z = d / (gamma[i] * p[i]) ---- */
    vmovsd  40(%rax), %xmm3             /* gamma[i] */
    vmulsd  32(%rax), %xmm3, %xmm3      /* gamma[i]*p[i] */
    vdivsd  %xmm3, %xmm0, %xmm3         /* z */

    /* ---- t1 = clamp((0.85 - b)/0.10, 0, 1) ---- */
    vsubsd  %xmm2, %xmm8, %xmm2         /* 0.85 - b */
    vmulsd  %xmm9, %xmm2, %xmm2         /* /0.10 */
    vmaxsd  %xmm14, %xmm2, %xmm2        /* max(.,0) */
    vminsd  %xmm12, %xmm2, %xmm2        /* min(.,1) */

    /* ---- t2 = min((0.75 - z)/0.50, 1) ---- */
    vsubsd  %xmm3, %xmm10, %xmm3        /* 0.75 - z */
    vmulsd  %xmm11, %xmm3, %xmm3        /* /0.50 */
    vminsd  %xmm12, %xmm3, %xmm3        /* min(.,1) */

    /* ---- f = min(max(t1,t2), 1) ---- */
    vmaxsd  %xmm3, %xmm2, %xmm2
    vminsd  %xmm12, %xmm2, %xmm2

    /* ---- select: u[i+1] < u[i] ? f : 1.0 ---- */
    vmovsd  64(%rax), %xmm4             /* u[i+1] : +56+8 */
    vmovsd  8(%rax), %xmm5              /* u[i]   */
    vcmpltsd %xmm5, %xmm4, %xmm6        /* mask = (u[i+1] < u[i]) */
    vblendvpd %xmm6, %xmm2, %xmm12, %xmm2

    vmovsd  %xmm2, (%rdx,%rcx,8)

    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 8
.LC_p85:    .quad 0x3feb333333333333        /* 0.85 */
.LC_i10:    .quad 0x4024000000000000        /* 10.0 = 1/0.10 */
.LC_p75:    .quad 0x3fe8000000000000        /* 0.75 */
.LC_i50:    .quad 0x4000000000000000        /* 2.0  = 1/0.50 */
.LC_one:    .quad 0x3ff0000000000000        /* 1.0 */
.LC_tiny:   .quad 0x2b2bff2ee48e0530        /* 1e-99 */
.LC_absm:   .quad 0x7fffffffffffffff        /* abs mask */

    .section .note.GNU-stack,"",@progbits
