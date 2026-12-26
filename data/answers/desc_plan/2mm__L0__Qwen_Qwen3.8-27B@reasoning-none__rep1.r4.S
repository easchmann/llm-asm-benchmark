    .globl mm2
    .text
    .p2align 4

mm2:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Arguments on stack (System V ABI):
    # Original RSP at entry pointed to:
    # [orig_rsp + 0] = tmp (7th arg)
    # [orig_rsp + 8] = A   (8th arg)
    # [orig_rsp + 16] = B  (9th arg)
    # [orig_rsp + 24] = C  (10th arg)
    # [orig_rsp + 32] = D  (11th arg)
    #
    # We pushed 6 registers, so current RSP = orig_rsp - 48
    # Therefore:
    # [rsp + 48] = tmp
    # [rsp + 56] = A
    # [rsp + 64] = B
    # [rsp + 72] = C
    # [rsp + 80] = D

    mov    48(%rsp), %rbx       # tmp
    mov    56(%rsp), %rbp       # A
    mov    64(%rsp), %r15       # B
    mov    72(%rsp), %r14       # C
    mov    80(%rsp), %r13       # D

    # Move scalar arguments to dedicated registers
    mov    %rdi, %r12           # ni
    mov    %rsi, %r11           # nj
    mov    %rdx, %r10           # nk
    mov    %rcx, %r9            # nl
    # xmm0 holds alpha
    # xmm1 holds beta

    # Check if ni is zero
    test   %r12, %r12
    jle    .Ldone

    # Check if nj is zero - if so, skip phase 1
    test   %r11, %r11
    jle    .Lphase2

    # ----------------------------------------------------------------------
    # Phase 1: Compute tmp = alpha * (A * B)
    # tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # ----------------------------------------------------------------------
    # Check if nk is zero - if so, tmp will be all zeros
    test   %r10, %r10
    jle    .Lp1_zero

.Lp1_start:
    xor    %rax, %rax           # i = 0

.Lp1_outer:
    # Compute pointers for row i
    # A_row = A + i * nk * 8
    mov    %rax, %r8
    imul   %r10, %r8            # r8 = i * nk
    lea    (%rbp, %r8, 8), %rsi # rsi = &A[i][0]

    # tmp_row = tmp + i * nj * 8
    mov    %rax, %r8
    imul   %r11, %r8            # r8 = i * nj
    lea    (%rbx, %r8, 8), %rdi # rdi = &tmp[i][0]

    xor    %rdx, %rdx           # j = 0

.Lp1_j:
    # Check if j >= nj
    cmp    %r11, %rdx
    jge    .Lp1_next_i

    # Initialize sum to 0
    vxorpd %xmm2, %xmm2, %xmm2

    xor    %rcx, %rcx           # k = 0

.Lp1_k:
    # Check if k >= nk
    cmp    %r10, %rcx
    jge    .Lp1_k_done

    # Load A[i][k]
    movsd  (%rsi, %rcx, 8), %xmm3

    # Load B[k][j] = B[k * nj + j]
    # Address = r15 + k * nj * 8 + j * 8
    mov    %rcx, %r8
    imul   %r11, %r8            # r8 = k * nj
    lea    (%r15, %r8, 8), %r8  # r8 = &B[k][0]
    lea    (%r8, %rdx, 8), %r8  # r8 = &B[k][j]
    movsd  (%r8), %xmm4

    # Product = A[i][k] * B[k][j]
    vmulsd %xmm4, %xmm3, %xmm5

    # Sum += Product
    vaddsd %xmm5, %xmm2, %xmm2

    inc    %rcx
    jmp    .Lp1_k

.Lp1_k_done:
    # sum *= alpha
    vmulsd %xmm0, %xmm2, %xmm2

    # Store to tmp[i][j]
    movsd  %xmm2, (%rdi, %rdx, 8)

    inc    %rdx
    jmp    .Lp1_j

.Lp1_next_i:
    inc    %rax
    cmp    %r12, %rax
    jl     .Lp1_outer
    jmp    .Lphase2

.Lp1_zero:
    # nk == 0, so tmp[i][j] = 0 for all i,j
    # Initialize all of tmp to 0.0
    xor    %rax, %rax           # i = 0

.Lp1_zero_i:
    cmp    %r12, %rax
    jge    .Lphase2

    # tmp_row = tmp + i * nj * 8
    mov    %rax, %r8
    imul   %r11, %r8            # r8 = i * nj
    lea    (%rbx, %r8, 8), %rdi # rdi = &tmp[i][0]

    xor    %rdx, %rdx           # j = 0

.Lp1_zero_j:
    cmp    %r11, %rdx
    jge    .Lp1_zero_next_i

    movsd  $0.0, (%rdi, %rdx, 8)
    inc    %rdx
    jmp    .Lp1_zero_j

.Lp1_zero_next_i:
    inc    %rax
    jmp    .Lp1_zero_i

    # ----------------------------------------------------------------------
    # Phase 2: Update D = beta * D + tmp * C
    # D[i][j] = beta * D[i][j] + sum_{k=0}^{nj-1} tmp[i][k] * C[k][j]
    # ----------------------------------------------------------------------
.Lphase2:
    # Check if nl is zero - if so, nothing to do for D
    test   %r9, %r9
    jle    .Ldone

    xor    %rax, %rax           # i = 0

.Lp2_outer:
    cmp    %r12, %rax
    jge    .Ldone

    # Compute pointers for row i
    # tmp_row = tmp + i * nj * 8
    mov    %rax, %r8
    imul   %r11, %r8            # r8 = i * nj
    lea    (%rbx, %r8, 8), %rsi # rsi = &tmp[i][0]

    # D_row = D + i * nl * 8
    mov    %rax, %r8
    imul   %r9, %r8             # r8 = i * nl
    lea    (%r13, %r8, 8), %rdi # rdi = &D[i][0]

    xor    %rdx, %rdx           # j = 0

.Lp2_j:
    # Check if j >= nl
    cmp    %r9, %rdx
    jge    .Lp2_next_i

    # Load D[i][j]
    movsd  (%rdi, %rdx, 8), %xmm2
    # D[i][j] *= beta
    vmulsd %xmm1, %xmm2, %xmm2

    # If nj is 0, skip the k-loop
    test   %r11, %r11
    je     .Lp2_k_done

    xor    %rcx, %rcx           # k = 0

.Lp2_k:
    # Check if k >= nj
    cmp    %r11, %rcx
    jge    .Lp2_k_done

    # Load tmp[i][k]
    movsd  (%rsi, %rcx, 8), %xmm3

    # Load C[k][j] = C[k * nl + j]
    # Address = r14 + k * nl * 8 + j * 8
    mov    %rcx, %r8
    imul   %r9, %r8             # r8 = k * nl
    lea    (%r14, %r8, 8), %r8  # r8 = &C[k][0]
    lea    (%r8, %rdx, 8), %r8  # r8 = &C[k][j]
    movsd  (%r8), %xmm4

    # Product = tmp[i][k] * C[k][j]
    vmulsd %xmm4, %xmm3, %xmm5

    # D[i][j] += Product
    vaddsd %xmm5, %xmm2, %xmm2

    inc    %rcx
    jmp    .Lp2_k

.Lp2_k_done:
    # Store back to D[i][j]
    movsd  %xmm2, (%rdi, %rdx, 8)

    inc    %rdx
    jmp    .Lp2_j

.Lp2_next_i:
    inc    %rax
    jmp    .Lp2_outer

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
