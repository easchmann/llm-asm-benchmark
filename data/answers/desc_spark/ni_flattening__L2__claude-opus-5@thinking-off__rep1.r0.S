    .text
    .globl ni_flattening
    .type ni_flattening, @function

/* void ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * q[7*(i+2)+v]; for cell i let base = q + 7*8*(i+2) = q + 56*i + 112
 *   p_i      = base[4*8 + 0]
 *   gamma_i  = base[5*8]
 *   u_i      = base[1*8]
 *   u_{i+1}  = base[1*8 + 56]
 *   p_{i+1}  = base[4*8 + 56]
 *   p_{i-1}  = base[4*8 - 56]
 *   p_{i+2}  = base[4*8 + 112]
 *   p_{i-2}  = base[4*8 - 112]
 */

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    /* base = q + 112 (cell 0 primitives) */
    leaq    112(%rsi), %rsi

    vmovsd  .Leta(%rip), %xmm8          /* eta = 1e-99          */
    vmovsd  .Lc085(%rip), %xmm9         /* 0.85                 */
    vmovsd  .Lc10(%rip), %xmm10         /* 10.0  = 1/(0.85-0.75)*/
    vmovsd  .Lc075(%rip), %xmm11        /* 0.75                 */
    vmovsd  .Lc2(%rip), %xmm12          /* 2.0   = 1/(0.75-0.25)*/
    vmovsd  .Lone(%rip), %xmm13         /* 1.0                  */
    vxorpd  %xmm14, %xmm14, %xmm14      /* 0.0                  */
    vmovsd  .Labs(%rip), %xmm15         /* abs mask             */

    xorl    %eax, %eax                  /* i = 0 */

.Lloop:
    /* ---- Delta p = |p_{i+1} - p_{i-1}| ---- */
    vmovsd  88(%rsi), %xmm0             /* p_{i+1}  (32+56)      */
    vsubsd  -24(%rsi), %xmm0, %xmm0     /* - p_{i-1} (32-56)     */
    vandpd  %xmm15, %xmm0, %xmm0        /* dp                    */

    /* ---- denom = max(eta, |p_{i+2} - p_{i-2}|) ---- */
    vmovsd  144(%rsi), %xmm1            /* p_{i+2}  (32+112)     */
    vsubsd  -80(%rsi), %xmm1, %xmm1     /* - p_{i-2} (32-112)    */
    vandpd  %xmm15, %xmm1, %xmm1
    vmaxsd  %xmm8, %xmm1, %xmm1

    /* ---- b = dp / denom ---- */
    vdivsd  %xmm1, %xmm0, %xmm1         /* b */

    /* ---- Z = dp / (gamma_i * p_i) ---- */
    vmovsd  40(%rsi), %xmm2             /* gamma_i */
    vmulsd  32(%rsi), %xmm2, %xmm2      /* gamma_i * p_i */
    vdivsd  %xmm2, %xmm0, %xmm2         /* Z */

    /* ---- a = max(0, min(1, (0.85 - b)*10)) ---- */
    vsubsd  %xmm1, %xmm9, %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vminsd  %xmm13, %xmm1, %xmm1
    vmaxsd  %xmm14, %xmm1, %xmm1        /* a */

    /* ---- t = min(1, (0.75 - Z)*2) ---- */
    vsubsd  %xmm2, %xmm11, %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vminsd  %xmm13, %xmm2, %xmm2

    /* ---- f = max(a, t) ---- */
    vmaxsd  %xmm2, %xmm1, %xmm1

    /* ---- if !(u_{i+1} < u_i) then f = 1 ---- */
    vmovsd  64(%rsi), %xmm3             /* u_{i+1} (8+56) */
    vmovsd  8(%rsi), %xmm4              /* u_i            */
    vcmpltsd %xmm4, %xmm3, %xmm5        /* mask = u_{i+1} < u_i */
    vblendvpd %xmm5, %xmm1, %xmm13, %xmm1

    vmovsd  %xmm1, (%rdx,%rax,8)

    addq    $56, %rsi
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Leta:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lc10:
    .double 10.0
.Lc2:
    .double 2.0
.Lone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
