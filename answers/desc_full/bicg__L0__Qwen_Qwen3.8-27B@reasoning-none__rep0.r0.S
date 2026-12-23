    .globl bicg
    .text
    .code64

bicg:
    # Args (System V ABI, x86-64):
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = s
    # %r8  = q
    # %r9  = p
    # 7th arg (r) at [rsp+8]

    movq    8(%rsp), %r10       # r10 = r
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    # m in rdi, n in rsi, A in rdx, s in rcx, q in r8, p in r9, r in r10

    testq   %rdi, %rdi
    jle     .Lexit

    # Zero out s[0..m-1]
    movq    %rdi, %r12          # r12 = m
    xorq    %r11, %r11          # r11 = index for zeroing
    xorpd   %xmm0, %xmm0

.Lzero_s:
    cmpq    $4, %r12
    jl      .Lzero_s_tail
    movapd  %xmm0, 0(%rcx, %r11, 8)
    addq    $4, %r11
    subq    $4, %r12
    jmp     .Lzero_s

.Lzero_s_tail:
    testq   %r12, %r12
    je      .Lzero_s_done
    movapd  %xmm0, 0(%rcx, %r11, 8)
    addq    $8, %r11
    decq    %r12
    jmp     .Lzero_s_tail

.Lzero_s_done:
    # r12 = m (need to restore since we modified it)
    movq    %rdi, %r12

    # Main loop: for i = 0 to n-1
    testq   %rsi, %rsi
    jle     .Lexit

    xorq    %r13, %r13          # r13 = i

.Louter:
    # q[i] starts at 0
    xorpd   %xmm2, %xmm2        # xmm2 = q_i accum

    # r_i = r[i]
    movsd   0(%r10, %r13, 8), %xmm3   # xmm3 = r[i]

    # Compute A + i*m*8
    movq    %r13, %r14
    imulq   %rdi, %r14              # r14 = i * m
    leaq    0(%rdx, %r14, 8), %r14  # r14 = &A[i*m]

    # Inner loop j = 0..m-1
    xorq    %rbx, %rbx          # rbx = j
    xorq    %r11, %r11          # r11 = j (for s/p indexing, same as j)

.Linner:
    # Load A[i*m + j]
    movsd   0(%r14, %rbx, 8), %xmm4   # xmm4 = A_ij
    # Load p[j]
    movsd   0(%r9, %rbx, 8), %xmm5    # xmm5 = p_j

    # q_i += A_ij * p_j
    mulsd   %xmm5, %xmm4              # xmm4 = A_ij * p_j
    addsd   %xmm4, %xmm2              # xmm2 += A_ij * p_j

    # s[j] += r_i * A_ij
    # Need r_i * A_ij. xmm3 = r_i, we need A_ij again.
    # Let's reload A_ij or compute differently.
    # Actually, let me save A_ij in another way.
    # Let me reload:
    movsd   0(%r14, %rbx, 8), %xmm1   # xmm1 = A_ij
    mulsd   %xmm3, %xmm1              # xmm1 = r_i * A_ij
    movsd   0(%rcx, %rbx, 8), %xmm0   # xmm0 = s[j]
    addsd   %xmm1, %xmm0              # xmm0 += r_i * A_ij
    movsd   %xmm0, 0(%rcx, %rbx, 8)   # s[j] = xmm0

    addq    $1, %rbx
    addq    $1, %r11
    cmpq    %r12, %rbx
    jl      .Linner

    # Store q[i] = xmm2
    movsd   %xmm2, 0(%r8, %r13, 8)

    addq    $1, %r13
    cmpq    %rsi, %r13
    jl      .Louter

.Lexit:
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
