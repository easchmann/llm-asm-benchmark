    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    testq   %rdi, %rdi
    jz      .Lret

    xorq    %r8, %r8        # i = 0
    movq    %rsi, %r9       # r9 = pointer to row i of L (starts at L)

.Lirow:
    cmpq    %rdi, %r8
    jge     .Lret

    movq    %r8, %r11
    incq    %r11            # r11 = len = i + 1

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10      # j = 0

.Lvecloop:
    movq    %r11, %rax
    subq    %r10, %rax
    cmpq    $4, %rax
    jl      .Ltail

    vmovupd (%r9,%r10,8), %ymm1
    vmovupd (%rdx,%r10,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %r10
    jmp     .Lvecloop

.Ltail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 low = sum of the 4-wide partial sums

.Lscalarloop:
    cmpq    %r11, %r10
    jge     .Lstore
    vmovsd  (%r9,%r10,8), %xmm1
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Lscalarloop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    leaq    (%r9,%rdi,8), %r9       # advance row pointer by n elements
    incq    %r8
    jmp     .Lirow

.Lret:
    vzeroupper
    ret

    .size trmv, .-trmv
