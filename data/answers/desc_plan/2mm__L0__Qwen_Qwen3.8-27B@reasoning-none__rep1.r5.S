    .globl mm2
    .text
    .p2align 4

    .section .rodata
.Lzero:
    .quad 0.0
    .quad 0.0
    .section .text

mm2:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Arguments on stack (System V ABI):
    # After pushing 6 registers (48 bytes), the original stack arguments are at:
    # [rsp + 48] = tmp (7th arg)
    # [rsp + 56] = A   (8th arg)
    # [rsp + 64] = B   (9th arg)
    # [rsp + 72] = C   (10th arg)
    # [rsp + 80] = D   (11th arg)

    mov    48(%rsp), %rbx       # rbx = tmp
    mov    56(%rsp), %rbp       # rbp = A
    mov    64(%rsp), %r15       # r15 = B
    mov    72(%rsp), %r14       # r14 = C
    mov    80(%rsp), %r13       # r13 = D

    # Move scalar arguments to dedicated registers
    mov    %rdi, %r12           # r12 = ni
    mov    %rsi, %r11           # r11 = nj
    mov    %rdx, %r10           # r10 = nk
    mov    %rcx, %r9            # r9  = nl
    # xmm0 = alpha
    # xmm1 = beta

    # Check if ni is zero (or negative, though problem says >= 1)
    test   %r12, %r12
    jle    .Ldone

    # ----------------------------------------------------------------------
    # Phase 1: Compute tmp = alpha * (A * B)
    # tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # ----------------------------------------------------------------------
    # If nk is 0, tmp should be all zeros
    test   %r10, %r10
    jle    .Lp1_zero

    xor    %rax, %rax           # i = 0

.Lp1_outer:
    cmp    %r12, %rax           # if i >= ni
    jge    .Lphase2

    # Compute base pointers for row i
    # A_row = A + i * nk
    mov    %rax, %r8
    imul   %r10, %r8            # r8 = i * nk
    lea    (%rbp, %r8, 8), %rsi # rsi = &A[i][0]

    # tmp_row = tmp + i * nj
    mov    %rax, %r8
    imul   %r11, %r8            # r8 = i * nj
    lea    (%rbx, %r8, 8), %rdi # rdi = &tmp[i][0]

    xor    %rdx, %rdx           # j = 0

.Lp1_j:
    cmp    %r11, %rdx           # if j >= nj
    jge    .Lp1_next_i

    # Initialize sum to 0.0
    movsd  $.Lzero, %xmm2

    xor    %rcx, %rcx           # k = 0

.Lp1_k:
    cmp    %r10, %rcx           # if k >= nk
    jge    .Lp1_k_done

    # Load A[i][k]
    movsd  (%rsi, %rcx, 8), %xmm3

    # Load B[k][j]
    # B is nk x nj. B[k][j] is at index k * nj + j.
    mov    %rcx, %r8
    imul   %r11, %r8            # r8 = k * nj
    lea    (%rdx, %r8, 8), %r8  # r8 = (j + k*nj) * 8
    movsd  (%r15, %r8), %xmm4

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
    jmp    .Lp1_outer

.Lp1_zero:
    # If nk == 0, set all tmp[i][j] = 0.0
    xor    %rax, %rax           # i = 0

.Lp1_zero_outer:
    cmp    %r12, %rax
    jge    .Lphase2

    # tmp_row = tmp + i * nj
    mov    %rax, %r8
    imul   %r11, %r8
    lea    (%rbx, %r8, 8), %rdi

    xor    %rdx, %rdx           # j = 0

.Lp1_zero_inner:
    cmp    %r11, %rdx
    jge    .Lp1_zero_next_i

    movsd  $.Lzero, (%rdi, %rdx, 8)
    inc    %rdx
    jmp    .Lp1_zero_inner

.Lp1_zero_next_i:
    inc    %rax
    jmp    .Lp1_zero_outer

    # ----------------------------------------------------------------------
    # Phase 2: Update D = beta * D + tmp * C
    # D[i][j] = beta * D[i][j] + sum_{k=0}^{nj-1} tmp[i][k] * C[k][j]
    # ----------------------------------------------------------------------
.Lphase2:
    # If nl is 0, nothing to do
    test   %r9, %r9
    jle    .Ldone

    xor    %rax, %rax           # i = 0

.Lp2_outer:
    cmp    %r12, %rax           # if i >= ni
    jge    .Ldone

    # Compute base pointers for row i
    # tmp_row = tmp + i * nj
    mov    %rax, %r8
    imul   %r11, %r8
    lea    (%rbx, %r8, 8), %rsi # rsi = &tmp[i][0]

    # D_row = D + i * nl
    mov    %rax, %r8
    imul   %r9, %r8
    lea    (%r13, %r8, 8), %rdi # rdi = &D[i][0]

    xor    %rdx, %rdx           # j = 0

.Lp2_j:
    cmp    %r9, %rdx            # if j >= nl
    jge    .Lp2_next_i

    # Load D[i][j]
    movsd  (%rdi, %rdx, 8), %xmm2
    # D[i][j] *= beta
    vmulsd %xmm1, %xmm2, %xmm2

    xor    %rcx, %rcx           # k = 0

.Lp2_k:
    cmp    %r11, %rcx           # if k >= nj
    jge    .Lp2_k_done

    # Load tmp[i][k]
    movsd  (%rsi, %rcx, 8), %xmm3

    # Load C[k][j]
    # C is nj x nl. C[k][j] is at index k * nl + j.
    mov    %rcx, %r8
    imul   %r9, %r8             # r8 = k * nl
    lea    (%rdx, %r8, 8), %r8  # r8 = (j + k*nl) * 8
    movsd  (%r14, %r8), %xmm4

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
