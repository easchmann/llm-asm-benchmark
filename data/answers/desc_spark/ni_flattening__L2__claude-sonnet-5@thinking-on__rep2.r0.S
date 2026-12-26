/* ni_flattening: compute flattening coefficients per cell
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * q layout: cell k (k = i+2, k in [0, n+3]) has 7 doubles starting at
 * q + 56*k bytes: density, ux, uy, uz, pressure, gamma, internal energy.
 *
 * SysV AMD64: rdi = n, rsi = q, rdx = flat
 */

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
eta_const:
    .double 1e-99
c085:
    .double 0.85
c075:
    .double 0.75
c025:
    .double 0.25
c1:
    .double 1.0
c0:
    .double 0.0

    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    test    %rdi, %rdi
    jle     .Lret

    /* denom_a = 0.85 - 0.75, kept in xmm13 for the whole loop */
    movsd   c085(%rip), %xmm13
    subsd   c075(%rip), %xmm13

    /* denom_f = 0.75 - 0.25, kept in xmm14 for the whole loop */
    movsd   c075(%rip), %xmm14
    subsd   c025(%rip), %xmm14

    /* abs mask kept in xmm15 for the whole loop */
    movapd  abs_mask(%rip), %xmm15

    mov     %rdi, %r9          /* r9 = remaining count */
    xor     %rcx, %rcx         /* rcx = i, used for flat indexing */
    lea     112(%rsi), %r8     /* r8 = pointer to cell 0's fields (k=2) */

.Lloop:
    test    %r9, %r9
    jz      .Lret

    /* load the needed scalars */
    movsd   -24(%r8), %xmm0    /* p_{i-1} */
    movsd   88(%r8), %xmm1     /* p_{i+1} */
    movsd   -80(%r8), %xmm2    /* p_{i-2} */
    movsd   144(%r8), %xmm3    /* p_{i+2} */
    movsd   32(%r8), %xmm4     /* p_i */
    movsd   40(%r8), %xmm5     /* gamma_i */
    movsd   8(%r8), %xmm6      /* u_i */
    movsd   64(%r8), %xmm7     /* u_{i+1} */

    /* dp = |p_{i+1} - p_{i-1}| */
    subsd   %xmm0, %xmm1
    andpd   %xmm15, %xmm1      /* xmm1 = dp */

    /* denom = max(eta, |p_{i+2} - p_{i-2}|) */
    subsd   %xmm2, %xmm3
    andpd   %xmm15, %xmm3
    maxsd   eta_const(%rip), %xmm3

    /* b = dp / denom */
    movapd  %xmm1, %xmm9
    divsd   %xmm3, %xmm9       /* xmm9 = b */

    /* Z = dp / (gamma_i * p_i) */
    mulsd   %xmm5, %xmm4       /* xmm4 = gamma_i * p_i */
    movapd  %xmm1, %xmm10
    divsd   %xmm4, %xmm10      /* xmm10 = Z */

    /* a = max(0, min(1, (0.85 - b) / denom_a)) */
    movsd   c085(%rip), %xmm11
    subsd   %xmm9, %xmm11
    divsd   %xmm13, %xmm11
    minsd   c1(%rip), %xmm11
    maxsd   c0(%rip), %xmm11   /* xmm11 = a */

    /* fcand = min(1, (0.75 - Z) / denom_f) */
    movsd   c075(%rip), %xmm12
    subsd   %xmm10, %xmm12
    divsd   %xmm14, %xmm12
    minsd   c1(%rip), %xmm12   /* xmm12 = fcand */

    /* f = max(a, fcand) */
    maxsd   %xmm12, %xmm11     /* xmm11 = f */

    /* if u_{i+1} < u_i use f, else use 1.0 */
    comisd  %xmm6, %xmm7
    jb      .Luse_f
    movsd   c1(%rip), %xmm11
.Luse_f:
    movsd   %xmm11, (%rdx,%rcx,8)

    add     $56, %r8
    inc     %rcx
    dec     %r9
    jmp     .Lloop

.Lret:
    ret
    .size ni_flattening, .-ni_flattening
