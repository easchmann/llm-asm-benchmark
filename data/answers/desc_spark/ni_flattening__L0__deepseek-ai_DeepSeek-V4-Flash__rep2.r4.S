    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load constants
    xorpd   %xmm0, %xmm0          # zero
    movsd   .L_C0_1e_minus99(%rip), %xmm1   # 1e-99
    movsd   .L_C0_85(%rip), %xmm2          # 0.85
    movsd   .L_C0_10(%rip), %xmm3          # 0.10
    movsd   .L_C1_0(%rip), %xmm4           # 1.0
    movsd   .L_C0_75(%rip), %xmm5          # 0.75
    movsd   .L_C0_50(%rip), %xmm6          # 0.50

    # Loop counter: use rcx for i
    xorl    %ecx, %ecx            # i = 0

.Lloop:
    cmpq    %rdi, %rcx            # i < n?
    jge     .Lend

    # Compute base offset for q: 56 * (i+2) = 56*i + 112
    movq    %rcx, %r8
    imulq   $56, %r8, %r8
    addq    $112, %r8
    addq    %rsi, %r8             # r8 = q + 56*(i+2)

    # Load all needed pressures
    movsd   32(%r8), %xmm7        # Q(i, PRES)
    movsd   -56(%r8), %xmm8       # Q(i-1, PRES)
    movsd   56(%r8), %xmm9        # Q(i+1, PRES)
    movsd   -112(%r8), %xmm10     # Q(i-2, PRES)
    movsd   112(%r8), %xmm11      # Q(i+2, PRES)

    # dp = P(i+1) - P(i-1)
    movsd   %xmm9, %xmm12
    subsd   %xmm8, %xmm12         # dp
    # |dp|
    andpd   .L_abs_mask(%rip), %xmm12

    # dp2 = P(i+2) - P(i-2)
    movsd   %xmm11, %xmm13
    subsd   %xmm10, %xmm13        # dp2
    andpd   .L_abs_mask(%rip), %xmm13  # |dp2|

    # dp2 = max(dp2, 1e-99)
    maxsd   %xmm1, %xmm13

    # b = |dp| / dp2
    movapd  %xmm12, %xmm14
    divsd   %xmm13, %xmm14        # b in xmm14

    # z = |dp| / (Q(i, GAMC)*Q(i, PRES))
    movsd   48(%r8), %xmm15       # Q(i, GAMC)
    mulsd   %xmm7, %xmm15         # gamma * pressure
    movapd  %xmm12, %xmm13        # |dp|
    divsd   %xmm15, %xmm13        # z in xmm13

    # a = (0.85 - b) / 0.10, clamp to [0,1]
    movapd  %xmm2, %xmm7
    subsd   %xmm14, %xmm7         # 0.85 - b
    divsd   %xmm3, %xmm7          # / 0.10
    maxsd   %xmm0, %xmm7          # max(0, a)
    minsd   %xmm4, %xmm7          # min(1, a) -> a in xmm7

    # f = 1.0
    movapd  %xmm4, %xmm8          # f = 1.0

    # Check if Q(i+1, VELX) < Q(i, VELX)
    movsd   8(%r8), %xmm9         # Q(i, VELX)
    movsd   64(%r8), %xmm10       # Q(i+1, VELX) since offset 8+56=64
    comisd  %xmm10, %xmm9         # compare Q(i) : Q(i+1)
    jbe     .Lskip_if

    # fz = (0.75 - z) / 0.50, clamp to ≤ 1.0
    movapd  %xmm5, %xmm11
    subsd   %xmm13, %xmm11        # 0.75 - z
    divsd   %xmm6, %xmm11         # / 0.50
    minsd   %xmm4, %xmm11         # min(1, fz)

    # f = max(a, fz)
    maxsd   %xmm7, %xmm11
    movapd  %xmm11, %xmm8

.Lskip_if:
    # flat[i] = min(f, 1.0)
    minsd   %xmm4, %xmm8

    # Store to flat[i]
    movsd   %xmm8, (%rdx,%rcx,8)

    # Increment i
    incq    %rcx
    jmp     .Lloop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.L_abs_mask:
    .quad 0x7fffffffffffffff, 0
.L_C0_1e_minus99:
    .double 1e-99
.L_C0_85:
    .double 0.85
.L_C0_10:
    .double 0.10
.L_C1_0:
    .double 1.0
.L_C0_75:
    .double 0.75
.L_C0_50:
    .double 0.50
