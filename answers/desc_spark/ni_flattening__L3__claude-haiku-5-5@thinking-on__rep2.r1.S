/* ni_flattening: per-cell shock-flattening coefficient (x86-64 SysV, GNU as, AT&T) */
    .text
    .globl ni_flattening
    .type ni_flattening, @function

/*
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * rdi = n, rsi = q, rdx = flat
 * Cell k (k = -2..n+1) starts at q + 56*(k+2) bytes.
 * r8 always points at cell i-2 for the current i (starts at q, advances 56 bytes per i).
 * Offsets relative to r8:
 *   p(i-2)=32   p(i-1)=88   p(i)=144   p(i+1)=200   p(i+2)=256
 *   u(i)=120    u(i+1)=176  gamma(i)=152
 * rcx = i.
 */
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    movapd  .Labsmask(%rip), %xmm15     # sign-bit clear mask (for fabs)
    movsd   .Ltiny(%rip), %xmm14        # 1e-99
    movsd   .Lc085(%rip), %xmm13        # 0.85
    movsd   .Lc075(%rip), %xmm12        # 0.75
    movsd   .Lconst_one(%rip), %xmm11   # 1.0
    xorpd   %xmm10, %xmm10              # 0.0

    xorl    %ecx, %ecx                  # i = 0
    movq    %rsi, %r8                   # r8 = &cell(i-2)

.Lloop:
    /* d = |p(i+1) - p(i-1)| */
    movsd   200(%r8), %xmm0
    subsd   88(%r8), %xmm0
    andpd   %xmm15, %xmm0               # xmm0 = d
    movapd  %xmm0, %xmm2               # xmm2 = d (kept for z)

    /* e = max(|p(i+2) - p(i-2)|, 1e-99) */
    movsd   256(%r8), %xmm1
    subsd   32(%r8), %xmm1
    andpd   %xmm15, %xmm1
    maxsd   %xmm14, %xmm1

    /* b = d / e */
    divsd   %xmm1, %xmm0               # xmm0 = b

    /* Flattening applies only if u(i+1) < u(i); test as u(i) > u(i+1) (ordered) */
    movsd   120(%r8), %xmm3            # u(i)
    ucomisd 176(%r8), %xmm3            # compare u(i) with u(i+1)
    jbe     .Lone                       # not (u(i+1) < u(i)) or unordered -> 1

    /* f1 = clamp((0.85 - b) / 0.10, 0, 1) */
    movapd  %xmm13, %xmm4
    subsd   %xmm0, %xmm4
    divsd   .Lc010(%rip), %xmm4
    maxsd   %xmm10, %xmm4
    minsd   %xmm11, %xmm4

    /* z = d / (gamma(i) * p(i)) */
    movsd   152(%r8), %xmm5            # gamma(i)
    mulsd   144(%r8), %xmm5            # gamma * p(i)
    movapd  %xmm2, %xmm6
    divsd   %xmm5, %xmm6               # z

    /* f2 = min((0.75 - z) / 0.50, 1) */
    movapd  %xmm12, %xmm7
    subsd   %xmm6, %xmm7
    divsd   .Lc050(%rip), %xmm7
    minsd   %xmm11, %xmm7

    /* flat = min(max(f1, f2), 1) */
    maxsd   %xmm7, %xmm4
    minsd   %xmm11, %xmm4
    movsd   %xmm4, (%rdx,%rcx,8)
    jmp     .Lnext

.Lone:
    movsd   %xmm11, (%rdx,%rcx,8)

.Lnext:
    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 4
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Ltiny:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lc010:
    .double 0.10
.Lc050:
    .double 0.50
.Lconst_one:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
