.section .rodata
.align 16
c_1e_99:    .double 1e-99
c_0p85:     .double 0.85
c_10:       .double 10.0
c_0p75:     .double 0.75
c_2:        .double 2.0
c_1:        .double 1.0
c_0:        .double 0.0
sign_mask:  .quad 0x7fffffffffffffff

.section .text
.align 16
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    /* Arguments:
     *   %rdi = n (long)
     *   %rsi = q (const double*)
     *   %rdx = flat (double*)
     */

    /* Load constants into XMM registers (broadcast to both lanes) */
    movsd   c_1e_99(%rip), %xmm8
    unpcklpd %xmm8, %xmm8
    movsd   c_1(%rip), %xmm9
    unpcklpd %xmm9, %xmm9
    movsd   c_0(%rip), %xmm10
    unpcklpd %xmm10, %xmm10
    movsd   sign_mask(%rip), %xmm11
    unpcklpd %xmm11, %xmm11
    movsd   c_0p85(%rip), %xmm12
    unpcklpd %xmm12, %xmm12
    movsd   c_10(%rip), %xmm13
    unpcklpd %xmm13, %xmm13
    movsd   c_0p75(%rip), %xmm14
    unpcklpd %xmm14, %xmm14
    movsd   c_2(%rip), %xmm15
    unpcklpd %xmm15, %xmm15

    /* Check if n < 2 */
    cmpq    $1, %rdi
    jl      .Lreturn
    je      .Lscalar

    /* Vector loop (process 2 elements per iteration) */
    /* Set up base pointers:
     *   q_pres = q + 152 (PRES index 5: 7*(i+2)+5 = 7i+19, *8 = 56i+152)
     *   q_gamc = q + 160 (GAMC index 6: 7i+20, *8 = 56i+160)
     *   q_velx = q + 120 (VELX index 1: 7i+15, *8 = 56i+120)
     */
    leaq    152(%rsi), %r8      /* q_pres */
    leaq    160(%rsi), %r9      /* q_gamc */
    leaq    120(%rsi), %r10     /* q_velx */
    movq    %rdx, %r11          /* flat pointer */

    /* Loop counter = n/2 */
    movq    %rdi, %rcx
    shrq    $1, %rcx

.Lvector_loop:
    /* Load PRES values for two consecutive cells (i, i+1)
     * Offsets relative to q_pres (which points at cell i):
     *   i-2: -112, i-1: -56, i: 0, i+1: 56, i+2: 112, i+3: 168
     */
    movsd   -112(%r8), %xmm0
    movhpd  -56(%r8), %xmm0       /* xmm0 = pres_im2 = [pres(i-2), pres(i-1)] */
    movsd   -56(%r8), %xmm1
    movhpd  (%r8), %xmm1          /* xmm1 = pres_im1 = [pres(i-1), pres(i)] */
    movsd   56(%r8), %xmm2
    movhpd  112(%r8), %xmm2       /* xmm2 = pres_ip1 = [pres(i+1), pres(i+2)] */
    movsd   112(%r8), %xmm3
    movhpd  168(%r8), %xmm3       /* xmm3 = pres_ip2 = [pres(i+2), pres(i+3)] */
    movsd   (%r8), %xmm4
    movhpd  56(%r8), %xmm4        /* xmm4 = pres_i   = [pres(i),   pres(i+1)] */

    /* Load GAMC for i, i+1 */
    movsd   (%r9), %xmm5
    movhpd  56(%r9), %xmm5        /* xmm5 = gamc = [gamc(i), gamc(i+1)] */

    /* Load VELX for i, i+1, i+2 */
    movsd   (%r10), %xmm6
    movhpd  56(%r10), %xmm6       /* xmm6 = velx_i   = [velx(i), velx(i+1)] */
    movsd   56(%r10), %xmm7
    movhpd  112(%r10), %xmm7      /* xmm7 = velx_ip1 = [velx(i+1), velx(i+2)] */

    /* dp2 = pres_ip2 - pres_im2 */
    movapd  %xmm3, %xmm3
    subpd   %xmm0, %xmm3          /* xmm3 = dp2 */
    /* dp = pres_ip1 - pres_im1 */
    movapd  %xmm2, %xmm2
    subpd   %xmm1, %xmm2          /* xmm2 = dp */
    /* Absolute values */
    andpd   %xmm11, %xmm2
    andpd   %xmm11, %xmm3
    /* Keep a copy of dp for z computation */
    movapd  %xmm2, %xmm0          /* xmm0 = |dp| */
    /* b = dp / max(dp2, 1e-99) */
    maxpd   %xmm8, %xmm3
    divpd   %xmm3, %xmm2          /* xmm2 = b */
    /* z = dp / (gamc * pres_i) */
    mulpd   %xmm4, %xmm5          /* xmm5 = gamc * pres_i */
    divpd   %xmm5, %xmm0          /* xmm0 = z */

    /* a = (0.85 - b) * 10.0, clamp [0,1] */
    movapd  %xmm12, %xmm3         /* xmm3 = 0.85 */
    subpd   %xmm2, %xmm3          /* xmm3 = 0.85 - b */
    mulpd   %xmm13, %xmm3         /* xmm3 = a */
    maxpd   %xmm10, %xmm3
    minpd   %xmm9, %xmm3          /* xmm3 = a clamped */

    /* fz = (0.75 - z) * 2.0, min 1.0 */
    movapd  %xmm14, %xmm4         /* xmm4 = 0.75 */
    subpd   %xmm0, %xmm4          /* xmm4 = 0.75 - z */
    mulpd   %xmm15, %xmm4         /* xmm4 = fz */
    minpd   %xmm9, %xmm4          /* xmm4 = min(fz, 1.0) */

    /* f_true = max(a, fz) clamped to 1.0 */
    maxpd   %xmm4, %xmm3          /* xmm3 = max(a, fz) */
    minpd   %xmm9, %xmm3          /* xmm3 = f_true */

    /* Condition: velx_ip1 < velx_i */
    cmpltpd %xmm6, %xmm7          /* xmm7 = mask (1 where velx_ip1 < velx_i) */

    /* f = condition ? f_true : 1.0 */
    andpd   %xmm7, %xmm3          /* xmm3 = f_true where true */
    andnpd  %xmm9, %xmm7          /* xmm7 = ~mask & 1.0 */
    orpd    %xmm7, %xmm3          /* xmm3 = f */

    /* Store result */
    movupd  %xmm3, (%r11)

    /* Advance pointers */
    addq    $112, %r8             /* 56*2 */
    addq    $112, %r9
    addq    $112, %r10
    addq    $16, %r11             /* 8*2 */
    decq    %rcx
    jne     .Lvector_loop

    /* Check if there is a remaining element (n odd) */
    testq   $1, %rdi
    je      .Lreturn

.Lscalar:
    /* Scalar cleanup for last element (i = n-1) */
    /* Reload constants (they are still in xmm8-xmm15, but we'll use scalar ops) */
    /* We'll use xmm0-xmm7 for data, xmm8-xmm15 for constants (already broadcast). */

    /* Load data for last cell i */
    movsd   -112(%r8), %xmm0      /* pres_i_m2 */
    movsd   -56(%r8), %xmm1       /* pres_i_m1 */
    movsd   (%r8), %xmm2          /* pres_i */
    movsd   56(%r8), %xmm3        /* pres_i_p1 */
    movsd   112(%r8), %xmm4       /* pres_i_p2 */
    movsd   (%r9), %xmm5          /* gamc_i */
    movsd   (%r10), %xmm6         /* velx_i */
    movsd   56(%r10), %xmm7       /* velx_i_p1 */

    /* dp = pres_i_p1 - pres_i_m1 */
    movapd  %xmm3, %xmm3
    subsd   %xmm1, %xmm3          /* xmm3 = dp */
    /* dp2 = pres_i_p2 - pres_i_m2 */
    movapd  %xmm4, %xmm4
    subsd   %xmm0, %xmm4          /* xmm4 = dp2 */
    /* Absolute values */
    andpd   %xmm11, %xmm3
    andpd   %xmm11, %xmm4
    /* Keep copy of dp for z */
    movapd  %xmm3, %xmm0          /* xmm0 = |dp| */
    /* b = dp / max(dp2, 1e-99) */
    maxsd   %xmm8, %xmm4
    divsd   %xmm4, %xmm3          /* xmm3 = b */
    /* z = dp / (gamc * pres_i) */
    mulsd   %xmm2, %xmm5          /* xmm5 = gamc * pres_i */
    divsd   %xmm5, %xmm0          /* xmm0 = z */

    /* a = (0.85 - b) * 10.0, clamp [0,1] */
    movapd  %xmm12, %xmm4         /* xmm4 = 0.85 */
    subsd   %xmm3, %xmm4          /* xmm4 = 0.85 - b */
    mulsd   %xmm13, %xmm4         /* xmm4 = a */
    maxsd   %xmm10, %xmm4
    minsd   %xmm9, %xmm4          /* xmm4 = a clamped */

    /* fz = (0.75 - z) * 2.0, min 1.0 */
    movapd  %xmm14, %xmm5         /* xmm5 = 0.75 */
    subsd   %xmm0, %xmm5          /* xmm5 = 0.75 - z */
    mulsd   %xmm15, %xmm5         /* xmm5 = fz */
    minsd   %xmm9, %xmm5          /* xmm5 = fz */

    /* f_true = max(a, fz) clamped to 1.0 */
    maxsd   %xmm5, %xmm4
    minsd   %xmm9, %xmm4          /* xmm4 = f_true */

    /* Condition: velx_i_p1 < velx_i */
    ucomisd %xmm6, %xmm7          /* compare velx_i_p1 (xmm7) and velx_i (xmm6) */
    /* If velx_i_p1 < velx_i, use f_true, else use 1.0 */
    ja      .Lstore_one           /* if not less (CF=0 and ZF=0) */
    movapd  %xmm4, %xmm0          /* f = f_true */
    jmp     .Lstore_f
.Lstore_one:
    movapd  %xmm9, %xmm0          /* f = 1.0 */
.Lstore_f:
    /* Store result */
    movsd   %xmm0, (%r11)

.Lreturn:
    ret

.size ni_flattening, .-ni_flattening
