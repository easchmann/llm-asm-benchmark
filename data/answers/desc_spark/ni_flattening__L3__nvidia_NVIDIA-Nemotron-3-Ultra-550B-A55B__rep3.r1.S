.section .rodata
.align 16
const_0_85:   .double 0.85
const_0_10:   .double 0.10
const_0_75:   .double 0.75
const_0_50:   .double 0.50
const_1:      .double 1.0
const_1e_99:  .double 1e-99
const_0:      .double 0.0
abs_mask:     .quad 0x7fffffffffffffff

.section .text
.align 16
.global ni_flattening
.type ni_flattening, @function

ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    mov     %rdi, %rcx            /* rcx = n (loop counter) */
    mov     %rsi, %r8             /* r8 = q */
    add     $112, %r8             /* r8 = q + 112 (base address of cell 0) */
    mov     %rdx, %rsi            /* rsi = flat */

    /* Load constants into xmm8-xmm15 */
    vmovsd  const_0_85(%rip), %xmm8
    vmovsd  const_0_10(%rip), %xmm9
    vmovsd  const_0_75(%rip), %xmm10
    vmovsd  const_0_50(%rip), %xmm11
    vmovsd  const_1(%rip), %xmm12
    vmovsd  const_1e_99(%rip), %xmm13
    vmovsd  const_0(%rip), %xmm14
    movq    abs_mask(%rip), %xmm15   /* abs_mask in xmm15 (lower 64 bits) */

    test    %rcx, %rcx
    jz      .Lend

.align 16
.Lloop:
    /* Load cell i values (base in r8) */
    vmovsd  32(%r8), %xmm0        /* p_i */
    vmovsd  88(%r8), %xmm1        /* p_i1 */
    vmovsd  144(%r8), %xmm2       /* p_i2 */
    vmovsd  -24(%r8), %xmm3       /* p_im1 */
    vmovsd  -80(%r8), %xmm4       /* p_im2 */
    vmovsd  8(%r8), %xmm5         /* vx_i */
    vmovsd  64(%r8), %xmm6        /* vx_i1 */
    vmovsd  40(%r8), %xmm7        /* gamma_i */

    /* d = |p_i1 - p_im1| */
    vsubsd  %xmm3, %xmm1, %xmm3   /* xmm3 = p_i1 - p_im1 */
    vandpd  %xmm15, %xmm3, %xmm3  /* xmm3 = d */

    /* denom_b = |p_i2 - p_im2| */
    vsubsd  %xmm4, %xmm2, %xmm4   /* xmm4 = p_i2 - p_im2 */
    vandpd  %xmm15, %xmm4, %xmm4  /* xmm4 = denom_b */

    /* b = d / max(denom_b, 1e-99) */
    vmaxsd  %xmm13, %xmm4, %xmm4  /* xmm4 = max(denom_b, 1e-99) */
    vdivsd  %xmm4, %xmm3, %xmm4   /* xmm4 = b */

    /* z = d / (gamma_i * p_i) */
    vmulsd  %xmm0, %xmm7, %xmm7   /* xmm7 = gamma_i * p_i */
    vdivsd  %xmm7, %xmm3, %xmm3   /* xmm3 = z */

    /* Compare vx_i1 < vx_i */
    vucomisd %xmm5, %xmm6         /* compare vx_i1 (xmm6) and vx_i (xmm5) */
    jae     .Lelse                /* if vx_i1 >= vx_i, jump to else */

    /* if branch: */
    /* term1 = (0.85 - b) / 0.10 */
    vsubsd  %xmm4, %xmm8, %xmm0   /* xmm0 = 0.85 - b */
    vdivsd  %xmm9, %xmm0, %xmm0   /* xmm0 = term1 */

    /* clamp term1 to [0, 1] */
    vminsd  %xmm12, %xmm0, %xmm0  /* min(term1, 1.0) */
    vmaxsd  %xmm14, %xmm0, %xmm0  /* max(term1, 0.0) */

    /* term2 = (0.75 - z) / 0.50 */
    vsubsd  %xmm3, %xmm10, %xmm1  /* xmm1 = 0.75 - z */
    vdivsd  %xmm11, %xmm1, %xmm1  /* xmm1 = term2 */

    /* cap term2 at 1 */
    vminsd  %xmm12, %xmm1, %xmm1  /* term2_capped = min(term2, 1.0) */

    /* flat[i] = max(term1_clamped, term2_capped) */
    vmaxsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    jmp     .Lnext

.Lelse:
    vmovsd  %xmm12, (%rsi)        /* flat[i] = 1.0 */

.Lnext:
    add     $56, %r8              /* advance base to next cell (56 bytes per cell) */
    add     $8, %rsi              /* advance flat pointer */
    dec     %rcx
    jnz     .Lloop

.Lend:
    vzeroupper
    ret
