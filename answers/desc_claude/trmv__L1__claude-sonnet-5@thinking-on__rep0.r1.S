    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12

    xorq    %r8, %r8        # i = 0
    movq    %rsi, %r9       # r9 = pointer to start of row i (L + i*n)

.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Lend

    leaq    1(%r8), %r10    # r10 = m = i + 1  (number of valid elements in this row)
    xorq    %r11, %r11      # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator (4 lanes)

    movq    %r10, %rax
    andq    $3, %rax        # rax = m mod 4
    movq    %r10, %r12
    subq    %rax, %r12      # r12 = m - (m mod 4) : limit for vectorized loop

.Lvec_loop:
    cmpq    %r12, %r11
    jge     .Lvec_done
    vmovupd (%r9,%r11,8), %ymm1    # 4 elements of L row
    vmovupd (%rdx,%r11,8), %ymm2   # 4 elements of x
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r11
    jmp     .Lvec_loop

.Lvec_done:
    # horizontal reduce ymm0 -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar_loop:
    cmpq    %r10, %r11
    jge     .Lscalar_done
    vmovsd  (%r9,%r11,8), %xmm1
    vmovsd  (%rdx,%r11,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r11
    jmp     .Lscalar_loop

.Lscalar_done:
    vmovsd  %xmm0, (%rcx,%r8,8)

    # advance row pointer by n elements (n*8 bytes)
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %rax, %r9

    addq    $1, %r8
    jmp     .Lrow_loop

.Lend:
    popq    %r12

.Ldone:
    vzeroupper
    ret

    .size trmv, . - trmv
