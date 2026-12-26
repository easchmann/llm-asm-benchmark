/* spark_flattening: x86-64 System V, GNU as (AT&T syntax) */
    .text
    .globl spark_flattening
    .type spark_flattening, @function

/*
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * Cell c (c = -3 .. n+2) starts at q + 56*(c+3) bytes:
 *   +0 density, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 energy
 */
spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %ecx, %ecx                  # i = 0

.Louter:
    movsd   .Lone(%rip), %xmm0          # m = 1.0
    leaq    -1(%rcx), %r10              # j = i - 1
    leaq    1(%rcx), %r11               # j_end = i + 1

.Linner:
    /* rax = &cell[j] */
    leaq    3(%r10), %rax
    imulq   $56, %rax, %rax
    addq    %rsi, %rax

    /* d1 = |p[j+1] - p[j-1]| */
    movsd   88(%rax), %xmm1             # p[j+1]
    subsd   -24(%rax), %xmm1            # - p[j-1]
    andpd   .Labs(%rip), %xmm1
    movapd  %xmm1, %xmm5                # keep d1

    /* d2 = |p[j+2] - p[j-2]| */
    movsd   144(%rax), %xmm3            # p[j+2]
    subsd   -80(%rax), %xmm3            # - p[j-2]
    andpd   .Labs(%rip), %xmm3

    /* beta = d1 / max(d2, 1e-99) */
    movsd   .Ltiny(%rip), %xmm4
    maxsd   %xmm3, %xmm4
    movapd  %xmm5, %xmm1
    divsd   %xmm4, %xmm1                # xmm1 = beta

    /* f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75))) */
    movsd   .L085(%rip), %xmm6
    subsd   %xmm1, %xmm6                # 0.85 - beta
    movsd   .L085(%rip), %xmm7
    subsd   .L075(%rip), %xmm7          # 0.85 - 0.75
    divsd   %xmm7, %xmm6
    minsd   .Lone(%rip), %xmm6          # min(1, .)
    xorpd   %xmm8, %xmm8
    maxsd   %xmm8, %xmm6                # max(0, .)   -> xmm6 = f

    /* if (u[j+1] < u[j-1]) { f = max(f, min(1, (0.75 - z)/0.5)); }
       else f = 1 (leaves m unchanged since m <= 1) */
    movsd   64(%rax), %xmm8             # u[j+1]
    ucomisd -48(%rax), %xmm8            # compare with u[j-1]
    jae     .Lnext

    /* z = d1 / (gamma[j] * p[j]) */
    movsd   40(%rax), %xmm9             # gamma[j]
    mulsd   32(%rax), %xmm9             # * p[j]
    movapd  %xmm5, %xmm10
    divsd   %xmm9, %xmm10               # z

    /* g = min(1, (0.75 - z) / 0.5)  (0.75-0.25 == 0.5 exactly) */
    movsd   .L075(%rip), %xmm11
    subsd   %xmm10, %xmm11              # 0.75 - z
    addsd   %xmm11, %xmm11              # * 2 == / 0.5 exactly
    minsd   .Lone(%rip), %xmm11
    maxsd   %xmm11, %xmm6               # f = max(f, g)

    minsd   %xmm6, %xmm0                # m = min(m, f)

.Lnext:
    incq    %r10
    cmpq    %r11, %r10
    jle     .Linner

    /* flat[i] = m */
    movsd   %xmm0, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Louter

.Ldone:
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.Labs:                                  # sign-bit mask for fabs
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
.Lone:
    .double 1.0
.Ltiny:
    .double 1e-99
.L085:
    .double 0.85
.L075:
    .double 0.75

    .section .note.GNU-stack,"",@progbits
