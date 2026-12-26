    .text
    .globl  spark_flattening
    .type   spark_flattening, @function
# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   .Labsmask(%rip), %xmm8      # abs mask (low lane)
    movsd   .Ltiny(%rip), %xmm9         # 1e-99
    movsd   .Lc085(%rip), %xmm10        # 0.85
    movapd  %xmm10, %xmm11
    subsd   .Lc075(%rip), %xmm11        # 0.85 - 0.75
    movsd   .Lc075(%rip), %xmm12        # 0.75
    movapd  %xmm12, %xmm13
    subsd   .Lc025(%rip), %xmm13        # 0.75 - 0.25
    movsd   .Lone(%rip), %xmm14         # 1.0
    xorpd   %xmm15, %xmm15              # 0.0

    leaq    112(%rsi), %r8              # cell ii = -1 for i = 0 (index 2 * 56 bytes)
    xorq    %rcx, %rcx

.Louter:
    movapd  %xmm14, %xmm0               # m = 1.0
    movq    %r8, %rax
    movl    $3, %r9d

.Linner:
    # dp = P(ii+1) - P(ii-1)
    movsd   88(%rax), %xmm1
    subsd   -24(%rax), %xmm1
    # dp2 = P(ii+2) - P(ii-2)
    movsd   144(%rax), %xmm2
    subsd   -80(%rax), %xmm2
    andpd   %xmm8, %xmm1                # ad
    andpd   %xmm8, %xmm2                # ad2
    maxsd   %xmm9, %xmm2                # ad2 > 1e-99 ? ad2 : 1e-99
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3                # beta
    movapd  %xmm10, %xmm4
    subsd   %xmm3, %xmm4                # 0.85 - beta
    divsd   %xmm11, %xmm4               # f
    minsd   %xmm14, %xmm4               # f < 1 ? f : 1
    maxsd   %xmm15, %xmm4               # f > 0 ? f : 0

    movsd   64(%rax), %xmm5             # U(ii+1)
    movsd   -48(%rax), %xmm6            # U(ii-1)
    ucomisd %xmm5, %xmm6                # U(ii-1) > U(ii+1) ?
    jbe     .Lelse

    movsd   40(%rax), %xmm6             # gamc
    mulsd   32(%rax), %xmm6             # gamc * p
    movapd  %xmm1, %xmm7
    divsd   %xmm6, %xmm7                # z
    movapd  %xmm12, %xmm6
    subsd   %xmm7, %xmm6                # 0.75 - z
    divsd   %xmm13, %xmm6               # fz
    minsd   %xmm14, %xmm6               # fz < 1 ? fz : 1
    maxsd   %xmm6, %xmm4                # f > fz ? f : fz
    jmp     .Lmin
.Lelse:
    movapd  %xmm14, %xmm4               # f = 1.0
.Lmin:
    minsd   %xmm4, %xmm0                # m = m < f ? m : f

    addq    $56, %rax
    decl    %r9d
    jnz     .Linner

    movsd   %xmm0, (%rdx,%rcx,8)
    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Louter

.Ldone:
    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Ltiny:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lc025:
    .double 0.25
.Lone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
