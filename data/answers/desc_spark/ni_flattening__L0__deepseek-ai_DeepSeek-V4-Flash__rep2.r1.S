    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    # Preserve registers that need saving
    pushq   %rbx
    pushq   %rbp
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

    # Loop counter
    xorl    %r8d, %r8d            # i = 0

    # Precompute constants for offsets
    movq    %rdi, %r9             # save n
    shlq    $4, %r9               # n * 16 (for flat offset)

.Lloop:
    cmpq    %r9, %r8              # compare i*16 with n*16
    jge     .Lend

    # Compute indices for q: base = rsi + 7*8*(i+G) = rsi + 56*(i+2)
    movq    %r8, %r10
    shrq    $4, %r10              # actual i
    leaq    2(%r10), %r11         # i+2
    imulq   $56, %r11, %r11
    addq    %rsi, %r11            # q_base for cell i+2

    # i-2: offset = 56*(i) since we already have base+i*56
    movq    %r11, %r12
    subq    $224, %r12            # i-2

    # i-1: offset = 56*(i+1) = 56*i+56
    movq    %r11, %r13
    subq    $56, %r13             # i-1

    # i+1: offset = 56*(i+3) = 56*i+168
    movq    %r11, %r14
    addq    $56, %r14             # i+1

    # i+2: offset = 56*(i+4) = 56*i+224
    movq    %r11, %r15
    addq    $112, %r15            # i+2

    # Load pressures: PRES = offset 4 in struct (4*8=32)
    movsd   32(%r14), %xmm7       # Q(i+1, PRES)
    movsd   32(%r13), %xmm8       # Q(i-1, PRES)
    subsd   %xmm8, %xmm7          # dp = P(i+1) - P(i-1)
    movapd  %xmm7, %xmm8          # copy dp
    # abs(dp)
    andpd   .L_abs_mask(%rip), %xmm7

    movsd   32(%r15), %xmm9       # Q(i+2, PRES)
    movsd   32(%r12), %xmm10      # Q(i-2, PRES)
    subsd   %xmm10, %xmm9         # dp2 = P(i+2) - P(i-2)
    andpd   .L_abs_mask(%rip), %xmm9

    # dp2 = max(dp2, 1e-99)
    maxsd   %xmm1, %xmm9

    # b = dp / dp2
    divsd   %xmm9, %xmm7          # b in xmm7

    # z = dp / (Q(i, GAMC)*Q(i, PRES))
    # Q(i, GAMC) = Q(i+2, GAMC) since G=2
    movsd   48(%r11), %xmm9       # Q(i, GAMC) offset 6*8=48
    movsd   32(%r11), %xmm10      # Q(i, PRES)
    mulsd   %xmm10, %xmm9         # gamma * pressure
    # dp is in xmm8 (un-abs value)
    movapd  %xmm8, %xmm10
    divsd   %xmm9, %xmm10         # z in xmm10

    # a = (0.85 - b) / 0.10
    movapd  %xmm2, %xmm11
    subsd   %xmm7, %xmm11         # 0.85 - b
    divsd   %xmm3, %xmm11         # / 0.10
    # clamp to [0,1]
    maxsd   %xmm0, %xmm11         # max(0, a)
    minsd   %xmm4, %xmm11         # min(1, a) -> a in xmm11

    # f = 1.0
    movapd  %xmm4, %xmm12         # f = 1.0

    # Check if Q(i+1, VELX) < Q(i, VELX)
    movsd   8(%r14), %xmm13       # Q(i+1, VELX)
    movsd   8(%r11), %xmm14       # Q(i, VELX)
    comisd  %xmm13, %xmm14        # compare Q(i) - Q(i+1)
    jbe     .Lskip_if

    # fz = (0.75 - z) / 0.50
    movapd  %xmm5, %xmm13
    subsd   %xmm10, %xmm13        # 0.75 - z
    divsd   %xmm6, %xmm13         # / 0.50
    maxsd   %xmm0, %xmm13         # max(0, fz)
    minsd   %xmm4, %xmm13         # min(1, fz)

    # f = max(a, fz)
    maxsd   %xmm11, %xmm13
    movapd  %xmm13, %xmm12

.Lskip_if:
    # flat[i] = min(f, 1.0)
    minsd   %xmm4, %xmm12

    # Store to flat[i]
    movq    %rdx, %rax
    addq    %r8, %rax
    movsd   %xmm12, (%rax)

    # Increment i (i*16 += 16)
    addq    $16, %r8
    jmp     .Lloop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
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
