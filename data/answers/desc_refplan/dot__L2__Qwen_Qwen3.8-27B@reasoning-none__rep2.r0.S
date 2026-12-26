    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    # Return in xmm0

    mov     rax, rdi          # rax = n

    # Clear accumulators
    vpxor   xmm0, xmm0, xmm0
    vpxor   xmm1, xmm1, xmm1
    vpxor   xmm2, xmm2, xmm2
    vpxor   xmm3, xmm3, xmm3

    xor     r8, r8            # r8 = 0 (start index)

    # Vector part
    mov     rcx, rax
    and     rcx, rcx, -4      # rcx = n & -4
    test    rcx, rcx
    je      .Lskip_vec

.Lvec_loop:
    vmulsd  xmm4, (rsi, r8, 8), (rdx, r8, 8)
    vaddsd  xmm0, xmm0, xmm4
    vmulsd  xmm4, 8(rsi, r8, 8), 8(rdx, r8, 8)
    vaddsd  xmm1, xmm1, xmm4
    vmulsd  xmm4, 16(rsi, r8, 8), 16(rdx, r8, 8)
    vaddsd  xmm2, xmm2, xmm4
    vmulsd  xmm4, 24(rsi, r8, 8), 24(rdx, r8, 8)
    vaddsd  xmm3, xmm3, xmm4

    add     r8, r8, 4
    cmp     r8, rcx
    jl      .Lvec_loop

    # Reduce four accumulators into xmm0
    vaddsd  xmm0, xmm0, xmm1
    vaddsd  xmm0, xmm0, xmm2
    vaddsd  xmm0, xmm0, xmm3

.Lskip_vec:
    # Now handle remaining elements
    mov     rax, rdi          # rax = n
    cmp     r8, rax
    jge     .Ldone

.Lscalar_loop:
    vmulsd  xmm4, (rsi, r8, 8), (rdx, r8, 8)
    vaddsd  xmm0, xmm0, xmm4
    inc     r8
    cmp     r8, rax
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
