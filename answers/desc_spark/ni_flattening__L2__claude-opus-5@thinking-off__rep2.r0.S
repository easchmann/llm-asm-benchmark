    .text
    .globl ni_flattening
    .type ni_flattening, @function

/* void ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * q[7*(i+2)+v]; v: 0 rho, 1 u, 2 v, 3 w, 4 p, 5 gamma, 6 e
 *
 * Cell i base offset in bytes: 7*8*(i+2) = 56*i + 112
 */
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    /* constants */
    movsd   .LC_eta(%rip), %xmm8        /* 1e-99 */
    movsd   .LC_085(%rip), %xmm9        /* 0.85  */
    movsd   .LC_10inv(%rip), %xmm10     /* 1/0.10 */
    movsd   .LC_075(%rip), %xmm11       /* 0.75  */
    movsd   .LC_50inv(%rip), %xmm12     /* 1/0.50 */
    movsd   .LC_one(%rip), %xmm13       /* 1.0   */
    xorpd   %xmm14, %xmm14              /* 0.0   */

    /* base pointer for cell 0 */
    leaq    112(%rsi), %rcx             /* &q[7*2] == cell 0 */
    xorq    %rax, %rax                  /* i = 0 */

.Lloop:
    /* pressures: p_{i-2}..p_{i+2} at offsets 32 + 56*k from cell base */
    /* dp = |p_{i+1} - p_{i-1}| */
    movsd   88(%rcx), %xmm0             /* p_{i+1} : 56 + 32 */
    subsd   -24(%rcx), %xmm0            /* - p_{i-1} : -56 + 32 */
    andpd   .LC_absmask(%rip), %xmm0    /* xmm0 = dp */

    /* den = max(eta, |p_{i+2} - p_{i-2}|) */
    movsd   144(%rcx), %xmm1            /* p_{i+2} : 112 + 32 */
    subsd   -80(%rcx), %xmm1            /* - p_{i-2} : -112 + 32 */
    andpd   .LC_absmask(%rip), %xmm1
    maxsd   %xmm8, %xmm1

    /* b = dp / den */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2                /* b */

    /* a = max(0, min(1, (0.85 - b) * 1/0.10)) */
    movapd  %xmm9, %xmm3
    subsd   %xmm2, %xmm3
    mulsd   %xmm10, %xmm3
    minsd   %xmm13, %xmm3
    maxsd   %xmm14, %xmm3               /* a */

    /* Z = dp / (gamma_i * p_i) */
    movsd   40(%rcx), %xmm4             /* gamma_i */
    mulsd   32(%rcx), %xmm4             /* * p_i */
    divsd   %xmm4, %xmm0                /* Z */

    /* t = min(1, (0.75 - Z) * 1/0.50) ; f = max(a, t) */
    movapd  %xmm11, %xmm5
    subsd   %xmm0, %xmm5
    mulsd   %xmm12, %xmm5
    minsd   %xmm13, %xmm5
    maxsd   %xmm3, %xmm5                /* candidate f */

    /* select: if u_{i+1} < u_i use f, else 1.0 */
    movsd   64(%rcx), %xmm6             /* u_{i+1} : 56 + 8 */
    cmpltsd 8(%rcx), %xmm6              /* mask = (u_{i+1} < u_i) */
    andpd   %xmm6, %xmm5
    andnpd  %xmm13, %xmm6
    orpd    %xmm6, %xmm5

    movsd   %xmm5, (%rdx,%rax,8)

    addq    $56, %rcx
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.LC_eta:
    .double 1e-99
.LC_085:
    .double 0.85
.LC_10inv:
    .double 10.0
.LC_075:
    .double 0.75
.LC_50inv:
    .double 2.0
.LC_one:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
