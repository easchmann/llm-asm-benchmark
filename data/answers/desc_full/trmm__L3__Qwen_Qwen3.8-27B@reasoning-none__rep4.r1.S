    .text
    .globl trmm
    .type trmm, @function

trmm:
    # System V calling convention:
    #   rdi = m
    #   rsi = n
    #   xmm0 = alpha (double)
    #   rcx = A (pointer)
    #   r8  = B (pointer)
    #
    # Compute B = alpha * (A^T) * B
    # A is m x m unit lower triangular (row-major)
    # B is m x n (row-major), overwritten in-place
    #
    # (A^T)[i][k] = A[k][i], which is:
    #   1 if k == i (diagonal)
    #   A[k][i] if k > i (lower triangle of A)
    #   0 if k < i
    #
    # So: B_new[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B_old[k][j]
    # where A[i][i] = 1.
    #
    # We process row i of B at a time. Since we need B[k][j] for k >= i,
    # and we overwrite B[i][j] after computing it, processing i from 0 to m-1
    # is safe: when computing row i, rows i through m-1 of B are still original.
    #
    # For fixed i:
    #   acc[j] = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    #   B[i][j] = alpha * acc[j]
    #
    # Vectorize over j using AVX (4 doubles per ymm register).

    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r9
    push %r10
    push %r11

    # Save arguments
    mov %rdi, %r14        # r14 = m
    mov %rsi, %r15        # r15 = n
    mov %rcx, %r12        # r12 = A
    mov %r8,  %r13        # r13 = B
    # alpha is in xmm0, we'll broadcast it when needed

    # Loop over i from 0 to m-1
    xor %ebx, %ebx        # i = 0

.LI:
    # For this i, process all columns j of B
    xor %edx, %edx        # j = 0

    # Vectorized part: process 4 doubles at a time
.LJ_vec:
    cmp %r15, %rdx         # j >= n?
    jae .LJ_done

    # Check if we have at least 4 columns remaining
    mov %r15, %rax
    sub %rdx, %rax
    cmp $4, %rax
    jb .LJ_scalar

    # Vector block for j..j+3
    # Compute &B[i][j]
    mov %rbx, %rax
    imul %r15, %rax        # rax = i * n
    add %rdx, %rax         # rax = i*n + j
    lea (%r13, %rax, 8), %r9   # r9 = &B[i][j]

    # Load B[i][j..j+3] as accumulator
    vmovupd (%r9), %ymm0

    # Inner loop over k from i+1 to m-1
    mov %rbx, %rsi
    inc %rsi               # k = i+1

.LK:
    cmp %r14, %rsi         # k >= m?
    jae .LK_done

    # Compute &A[k][i]
    mov %rsi, %rax
    imul %r14, %rax        # rax = k * m
    add %rbx, %rax         # rax = k*m + i
    lea (%r12, %rax, 8), %r10  # r10 = &A[k][i]

    # Load A[k][i] and broadcast to all 4 lanes
    movsd (%r10), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Compute &B[k][j]
    mov %rsi, %rax
    imul %r15, %rax        # rax = k * n
    add %rdx, %rax         # rax = k*n + j
    lea (%r13, %rax, 8), %r11  # r11 = &B[k][j]

    # Load B[k][j..j+3]
    vmovupd (%r11), %ymm2

    # ymm0 += ymm1 * ymm2
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    inc %rsi
    jmp .LK

.LK_done:
    # Multiply by alpha
    vmovddup %xmm0, %ymm1
    vmulpd %ymm1, %ymm0, %ymm0

    # Store back to B[i][j..j+3]
    vmovupd %ymm0, (%r9)

    # j += 4
    add $4, %edx
    jmp .LJ_vec

    # Scalar tail: process remaining columns one at a time
.LJ_scalar:
    cmp %r15, %rdx
    jae .LJ_done

    # Compute &B[i][j]
    mov %rbx, %rax
    imul %r15, %rax
    add %rdx, %rax
    lea (%r13, %rax, 8), %r9   # r9 = &B[i][j]

    # Load B[i][j]
    movsd (%r9), %xmm0         # Wait, xmm0 holds alpha! Need to save it.

    # Oops, I need to save alpha. Let me use a different register.
    # Actually, I already have alpha in xmm0. Let me save it to memory or use another xmm.
    # Let me restructure: save alpha to a register at the beginning.

    # Actually, let me just save alpha to a local stack slot or use xmm5/xmm6.
    # Let me redo this part more carefully.

    # For now, let me just use a scalar approach that saves alpha.

    # Hmm, this is getting messy. Let me restart with a cleaner approach.

    .size trmm, .-trmm
    .section .note.GNU-stack, "", @progbits
