/* ni_flattening: NI shock-flattening coefficients (x86-64, SSE2, AT&T syntax)
 *
 * void ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * Cell j (j = -2 .. n+1) starts at q + 7*(j+2) doubles.
 * Within a cell: +8 = u (x-velocity), +32 = p (pressure), +40 = gamma.
 * r8 points at the base of cell i; neighbours are at fixed byte offsets.
 */

    .text
    .globl ni_flattening
    .type  ni_flattening, @function

ni_flattening:
    test    %rdi, %rdi
    jle     .Ldone

    /* Constants kept in registers */
    movsd   .Lc085(%rip), %xmm12      /* 0.85 */
    movsd   .Lc075(%rip), %xmm13      /* 0.75 */
    movsd   .Lc025(%rip), %xmm14      /* 0.25 */
    movapd  %xmm12, %xmm8
    subsd   %xmm13, %xmm8             /* xmm8 = 0.85 - 0.75 */
    movapd  %xmm13, %xmm9
    subsd   %xmm14, %xmm9             /* xmm9 = 0.75 - 0.25 */
    xorpd   %xmm10, %xmm10            /* 0.0 */
    movsd   .Lc1(%rip), %xmm11        /* 1.0 */
    movsd   .Leta(%rip), %xmm15       /* eta = 1e-99 */
    pcmpeqd %xmm7, %xmm7
    psrlq   $1, %xmm7                 /* abs mask (0x7FFF...) per lane */

    lea     112(%rsi), %r8            /* r8 = &cell(0) = q + 7*2 doubles */
    xor     %ecx, %ecx                /* i = 0 */

.Lloop:
    /* dp = |p_{i+1} - p_{i-1}| */
    movsd   88(%r8), %xmm0            /* p_{i+1} */
    subsd   -24(%r8), %xmm0           /* - p_{i-1} */
    andpd   %xmm7, %xmm0              /* xmm0 = dp */

    /* den = max(|p_{i+2} - p_{i-2}|, eta) */
    movsd   144(%r8), %xmm1           /* p_{i+2} */
    subsd   -80(%r8), %xmm1           /* - p_{i-2} */
    andpd   %xmm7, %xmm1
    maxsd   %xmm15, %xmm1             /* xmm1 = max(xmm1, eta) */

    /* b = dp / den */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2              /* xmm2 = b */

    /* Z = dp / (gamma * p) */
    movsd   40(%r8), %xmm3            /* gamma_i */
    mulsd   32(%r8), %xmm3            /* * p_i */
    divsd   %xmm3, %xmm0              /* xmm0 = Z */

    /* a = max(0, min(1, (0.85 - b) / (0.85 - 0.75))) */
    movapd  %xmm12, %xmm4
    subsd   %xmm2, %xmm4              /* 0.85 - b */
    divsd   %xmm8, %xmm4
    minsd   %xmm11, %xmm4
    maxsd   %xmm10, %xmm4             /* xmm4 = a */

    /* t = min(1, (0.75 - Z) / (0.75 - 0.25)) ; f = max(a, t) */
    movapd  %xmm13, %xmm5
    subsd   %xmm0, %xmm5              /* 0.75 - Z */
    divsd   %xmm9, %xmm5
    minsd   %xmm11, %xmm5
    maxsd   %xmm4, %xmm5              /* xmm5 = f (when u_{i+1} < u_i) */

    /* if u_{i+1} < u_i then f else 1 (ja is false on NaN) */
    movsd   8(%r8), %xmm6             /* u_i */
    ucomisd 64(%r8), %xmm6            /* compare u_i with u_{i+1} */
    ja      .Lkeep
    movsd   %xmm11, (%rdx,%rcx,8)     /* flat[i] = 1 */
    jmp     .Lnext
.Lkeep:
    movsd   %xmm5, (%rdx,%rcx,8)      /* flat[i] = f */

.Lnext:
    add     $56, %r8
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 8
.Lc085: .double 0.85
.Lc075: .double 0.75
.Lc025: .double 0.25
.Lc1:   .double 1.0
.Leta:  .double 1e-99

    .section .note.GNU-stack,"",@progbits
