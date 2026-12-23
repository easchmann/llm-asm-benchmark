.section .rodata
.align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
c_1e_99:
    .double 1e-99
c_0_85:
    .double 0.85
c_0_10:
    .double 0.10
c_0_75:
    .double 0.75
c_0_50:
    .double 0.50
c_1_0:
    .double 1.0
c_0_0:
    .double 0.0

.section .text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */

    /* Load constants into XMM registers */
    movapd abs_mask(%rip), %xmm7      /* absolute value mask */
    movsd c_1e_99(%rip), %xmm8        /* 1e-99 */
    movsd c_0_85(%rip), %xmm9         /* 0.85 */
    movsd c_0_10(%rip), %xmm10        /* 0.10 */
    movsd c_0_75(%rip), %xmm11        /* 0.75 */
    movsd c_0_50(%rip), %xmm12        /* 0.50 */
    movsd c_1_0(%rip), %xmm13         /* 1.0 */
    movsd c_0_0(%rip), %xmm14         /* 0.0 */

    xor %rcx, %rcx                 /* i = 0 */
    xor %r8, %r8                   /* 56*i = 0 */

.Lloop:
    cmp %rdi, %rcx
    jge .Lend

    /* Load pressures (PRES = 4) */
    movsd 144(%rsi, %r8), %xmm0      /* PRES_i */
    movsd 200(%rsi, %r8), %xmm1      /* PRES_i1 */
    movsd 88(%rsi, %r8), %xmm2       /* PRES_im1 */
    movsd 256(%rsi, %r8), %xmm3      /* PRES_i2 */
    movsd 32(%rsi, %r8), %xmm4       /* PRES_im2 */

    /* dp = PRES_i1 - PRES_im1 */
    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5               /* xmm5 = dp */

    /* dp2 = PRES_i2 - PRES_im2 */
    movsd %xmm3, %xmm6
    subsd %xmm4, %xmm6               /* xmm6 = dp2 */

    /* Absolute values */
    andpd %xmm7, %xmm5               /* |dp| */
    andpd %xmm7, %xmm6               /* |dp2| */

    /* b = dp / max(dp2, 1e-99) */
    movsd %xmm5, %xmm15              /* save |dp| for z */
    maxsd %xmm8, %xmm6               /* xmm6 = max(|dp2|, 1e-99) */
    divsd %xmm6, %xmm5               /* xmm5 = b */

    /* a = (0.85 - b) / 0.10 */
    movsd %xmm9, %xmm6               /* 0.85 */
    subsd %xmm5, %xmm6               /* 0.85 - b */
    divsd %xmm10, %xmm6              /* /0.10 */

    /* a = clamp(a, 0.0, 1.0) */
    maxsd %xmm14, %xmm6              /* max(a, 0.0) */
    minsd %xmm13, %xmm6              /* min(a, 1.0) -> a in xmm6 */

    /* z = dp / (GAMC_i * PRES_i) */
    movsd 152(%rsi, %r8), %xmm0      /* GAMC_i */
    mulsd 144(%rsi, %r8), %xmm0      /* GAMC_i * PRES_i */
    divsd %xmm0, %xmm15              /* xmm15 = z = |dp| / (GAMC_i * PRES_i) */

    /* f = 1.0 */
    movsd %xmm13, %xmm5              /* f = 1.0 */

    /* if (VELX_i1 < VELX_i) */
    movsd 176(%rsi, %r8), %xmm0      /* VELX_i1 */
    movsd 120(%rsi, %r8), %xmm1      /* VELX_i */
    ucomisd %xmm0, %xmm1             /* compare VELX_i1 and VELX_i */
    jbe .Lskip_if                    /* skip if VELX_i1 >= VELX_i */

    /* fz = (0.75 - z) / 0.50 */
    movsd %xmm11, %xmm2              /* 0.75 */
    subsd %xmm15, %xmm2              /* 0.75 - z */
    divsd %xmm12, %xmm2              /* /0.50 */

    /* fz = min(fz, 1.0) */
    minsd %xmm13, %xmm2

    /* f = max(a, fz) */
    maxsd %xmm6, %xmm2               /* xmm2 = max(a, fz) */
    movsd %xmm2, %xmm5               /* f = max(a, fz) */

.Lskip_if:
    /* flat[i] = min(f, 1.0) */
    minsd %xmm13, %xmm5
    movsd %xmm5, (%rdx, %rcx, 8)     /* store flat[i] */

    /* Next iteration */
    inc %rcx
    add $56, %r8
    jmp .Lloop

.Lend:
    ret
