.section .rodata
const_1:        .double 1.0
const_0_85:     .double 0.85
const_0_10:     .double 0.10
const_0_75:     .double 0.75
const_0_50:     .double 0.50
const_1e_99:    .double 1e-99
const_abs_mask: .quad 0x7FFFFFFFFFFFFFFF

.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    test    %rdi, %rdi
    jle     .Lend

    mov     %rdi, %rcx          /* loop counter */
    mov     %rsi, %r8           /* r8 = q */
    add     $112, %r8           /* r8 points to density of cell 0 (q + 7*2*8) */
    /* rdx = flat pointer, will be incremented by 8 each iteration */

    /* Load constants into xmm8-xmm15 */
    movsd   const_1(%rip), %xmm8
    movsd   const_0_85(%rip), %xmm9
    movsd   const_0_10(%rip), %xmm10
    movsd   const_0_75(%rip), %xmm11
    movsd   const_0_50(%rip), %xmm12
    movsd   const_1e_99(%rip), %xmm13
    movsd   const_abs_mask(%rip), %xmm14
    xorpd   %xmm15, %xmm15      /* xmm15 = 0.0 */

.Lloop:
    /* Load cell i data */
    movsd   32(%r8), %xmm0      /* p_i      (pressure) */
    movsd   8(%r8), %xmm6       /* vx_i     (x-velocity) */
    movsd   40(%r8), %xmm5      /* gamma_i  (adiabatic index) */
    movsd   -24(%r8), %xmm1     /* p_im1    (pressure i-1) */
    movsd   88(%r8), %xmm2      /* p_ip1    (pressure i+1) */
    movsd   -80(%r8), %xmm3     /* p_im2    (pressure i-2) */
    movsd   144(%r8), %xmm4     /* p_ip2    (pressure i+2) */
    movsd   64(%r8), %xmm7      /* vx_ip1   (x-velocity i+1) */

    /* d = |p_ip1 - p_im1| */
    subsd   %xmm1, %xmm2        /* xmm2 = p_ip1 - p_im1 */
    andpd   %xmm14, %xmm2       /* xmm2 = |d| */

    /* denom = max(|p_ip2 - p_im2|, 1e-99) */
    movsd   %xmm3, %xmm1        /* xmm1 = p_im2 */
    movsd   %xmm4, %xmm3        /* xmm3 = p_ip2 */
    subsd   %xmm1, %xmm3        /* xmm3 = p_ip2 - p_im2 */
    andpd   %xmm14, %xmm3       /* xmm3 = |denom| */
    maxsd   %xmm13, %xmm3       /* xmm3 = max(|denom|, 1e-99) */

    /* b = d / denom */
    movsd   %xmm2, %xmm1        /* xmm1 = d */
    divsd   %xmm3, %xmm1        /* xmm1 = b */

    /* z = d / (gamma_i * p_i) */
    mulsd   %xmm0, %xmm5        /* xmm5 = gamma_i * p_i */
    divsd   %xmm5, %xmm2        /* xmm2 = z */

    /* Compare vx_ip1 < vx_i */
    ucomisd %xmm6, %xmm7        /* compare vx_i (xmm6) with vx_ip1 (xmm7) */
    jae     .Lelse              /* if vx_ip1 >= vx_i, jump to else */

    /* term1 = clamp((0.85 - b) / 0.10, 0, 1) */
    movsd   %xmm9, %xmm3        /* xmm3 = 0.85 */
    subsd   %xmm1, %xmm3        /* xmm3 = 0.85 - b */
    divsd   %xmm10, %xmm3       /* xmm3 = (0.85 - b) / 0.10 */
    maxsd   %xmm15, %xmm3       /* clamp lower to 0 */
    minsd   %xmm8, %xmm3        /* clamp upper to 1 */

    /* term2 = min((0.75 - z) / 0.50, 1) */
    movsd   %xmm11, %xmm4       /* xmm4 = 0.75 */
    subsd   %xmm2, %xmm4        /* xmm4 = 0.75 - z */
    divsd   %xmm12, %xmm4       /* xmm4 = (0.75 - z) / 0.50 */
    minsd   %xmm8, %xmm4        /* cap at 1 */

    /* flat[i] = max(term1, term2) capped at 1 */
    maxsd   %xmm4, %xmm3
    minsd   %xmm8, %xmm3
    movsd   %xmm3, (%rdx)       /* store result */
    jmp     .Lnext

.Lelse:
    /* flat[i] = 1 */
    movsd   %xmm8, (%rdx)

.Lnext:
    add     $56, %r8            /* advance to next cell (7 doubles * 8 bytes) */
    add     $8, %rdx            /* advance flat pointer */
    dec     %rcx
    jnz     .Lloop

.Lend:
    ret
.size ni_flattening, .-ni_flattening
