.section .rodata
.align 16
abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
eta:
    .double 1e-99
c0_85:
    .double 0.85
c0_75:
    .double 0.75
c0_10:
    .double 0.10
c0_50:
    .double 0.50
one:
    .double 1.0
zero:
    .double 0.0

.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    testq   %rdi, %rdi
    jle     .Lreturn

    /* Load constants into XMM8-XMM15 */
    vmovq   abs_mask(%rip), %xmm8
    vmovsd  eta(%rip), %xmm9
    vmovsd  c0_85(%rip), %xmm10
    vmovsd  c0_75(%rip), %xmm11
    vmovsd  c0_10(%rip), %xmm12
    vmovsd  c0_50(%rip), %xmm13
    vmovsd  one(%rip), %xmm14
    vmovsd  zero(%rip), %xmm15

    /* Base pointer for q (starts at cell -2) */
    movq    %rsi, %r8
    /* Loop index i */
    xorq    %rcx, %rcx

.Lloop:
    /* Load pressures and velocities for cell i (base = %r8) */
    /* Offsets in bytes: each cell = 7 doubles = 56 bytes */
    /* p_im2 = p[i-2] at offset 4*8 = 32 */
    vmovsd  32(%r8), %xmm4
    /* p_im1 = p[i-1] at offset 11*8 = 88 */
    vmovsd  88(%r8), %xmm1
    /* p_i   = p[i]   at offset 18*8 = 144 */
    vmovsd  144(%r8), %xmm2
    /* p_ip1 = p[i+1] at offset 25*8 = 200 */
    vmovsd  200(%r8), %xmm0
    /* p_ip2 = p[i+2] at offset 32*8 = 256 */
    vmovsd  256(%r8), %xmm3

    /* u_i   = u[i]   at offset 15*8 = 120 */
    vmovsd  120(%r8), %xmm5
    /* u_ip1 = u[i+1] at offset 22*8 = 176 */
    vmovsd  176(%r8), %xmm6
    /* gamma_i at offset 19*8 = 152 */
    vmovsd  152(%r8), %xmm7

    /* Delta_p = |p_ip1 - p_im1| */
    vsubsd  %xmm1, %xmm0, %xmm0
    vandpd  %xmm8, %xmm0, %xmm0

    /* Save Delta_p for Z calculation */
    vmovapd %xmm0, %xmm3

    /* denom = |p_ip2 - p_im2| */
    vmovsd  256(%r8), %xmm1       /* reload p_ip2 */
    vsubsd  %xmm4, %xmm1, %xmm1   /* p_ip2 - p_im2 */
    vandpd  %xmm8, %xmm1, %xmm1   /* |denom| */

    /* b = Delta_p / max(eta, denom) */
    vmaxsd  %xmm9, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm0   /* b in xmm0 */

    /* Z = Delta_p / (gamma_i * p_i) */
    vmulsd  %xmm2, %xmm7, %xmm7   /* gamma_i * p_i */
    vdivsd  %xmm7, %xmm3, %xmm3   /* Z in xmm3 */

    /* a = (0.85 - b) / 0.10 */
    vsubsd  %xmm0, %xmm10, %xmm1
    vdivsd  %xmm12, %xmm1, %xmm1
    vmaxsd  %xmm15, %xmm1, %xmm1  /* max(0, a) */
    vminsd  %xmm14, %xmm1, %xmm1  /* min(1, a) -> a in xmm1 */

    /* f_temp = (0.75 - Z) / 0.50 */
    vsubsd  %xmm3, %xmm11, %xmm4
    vdivsd  %xmm13, %xmm4, %xmm4
    vminsd  %xmm14, %xmm4, %xmm4  /* min(1, f_temp) */
    vmaxsd  %xmm1, %xmm4, %xmm4   /* max(a, f_temp) -> f in xmm4 */

    /* if u_{i+1} < u_i then f = xmm4 else f = 1.0 */
    /* Compare u_ip1 (xmm6) with u_i (xmm5) */
    vucomisd %xmm6, %xmm5
    ja      .Ltrue                /* jump if u_i > u_{i+1} (CF=0, ZF=0) */
    vmovapd %xmm14, %xmm4         /* f = 1.0 */
.Ltrue:
    vmovsd  %xmm4, (%rdx, %rcx, 8)

    /* Next iteration */
    addq    $1, %rcx
    addq    $56, %r8
    cmpq    %rdi, %rcx
    jl      .Lloop

.Lreturn:
    ret

.size ni_flattening, .-ni_flattening
