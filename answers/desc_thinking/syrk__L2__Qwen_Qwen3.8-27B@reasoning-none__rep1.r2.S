# syrk: C = alpha * A * A^T + beta * C on lower triangle
# C is n x n, A is n x m, both row-major.
# System V ABI:
#   %rdi = n
#   %rsi = m
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rdx = C pointer
#   %rcx = A pointer

    .text
    .globl syrk
    .type syrk, @function
    .align 16
syrk:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11

    # Save arguments to callee-saved registers
    movq %rdi, %r14       # r14 = n
    movq %rsi, %r15       # r15 = m
    movq %rdx, %r12       # r12 = C pointer
    movq %rcx, %r13       # r13 = A pointer

    # Save alpha and beta to xmm registers (preserve across loops)
    movsd %xmm0, %xmm6    # xmm6 = alpha
    movsd %xmm1, %xmm7    # xmm7 = beta

    # Outer loop: i from 0 to n-1
    xorq %rbx, %rbx       # rbx = i

.L_outer_loop:
    cmpq %r14, %rbx
    jge .L_done

    # Compute row pointer for C[i]
    movq %rbx, %r8
    imulq %r14, %r8       # r8 = i * n
    leaq (%r12, %r8, 8), %r8   # r8 = &C[i][0]

    # Compute row pointer for A[i]
    movq %rbx, %r9
    imulq %r15, %r9       # r9 = i * m
    leaq (%r13, %r9, 8), %r9   # r9 = &A[i][0]

    # Inner loop: j from 0 to i
    xorq %r10, %r10       # r10 = j

.L_inner_loop:
    cmpq %r10, %rbx
    jg .L_next_i

    # Compute row pointer for A[j]
    movq %r10, %r11
    imulq %r15, %r11      # r11 = j * m
    leaq (%r13, %r11, 8), %r11  # r11 = &A[j][0]

    # Compute dot product of A[i] (%r9) and A[j] (%r11)
    xorpd %xmm0, %xmm0    # accumulator in xmm0
    xorq %r11, %r11       # Wait, we just used r11 as pointer. Let me use a different register.
    
    # Let me restart with cleaner register usage
    # A[i] is at %r9, A[j] is at... let me recompute
    # Actually, I need a counter for k. Let me use %rcx as counter (it's caller-saved)
    
    # Recompute A[j] pointer properly
    movq %r10, %rax
    imulq %r15, %rax      # rax = j * m
    leaq (%r13, %rax, 8), %rax  # rax = &A[j][0]

    # Now compute dot product of A[i] (%r9) and A[j] (%rax)
    xorpd %xmm0, %xmm0    # accumulator in xmm0
    xorq %rcx, %rcx       # rcx = k (counter)

.L_dot_loop:
    cmpq %r15, %rcx
    jge .L_dot_done

    # Load A[i][k] and A[j][k]
    movsd (%r9, %rcx, 8), %xmm1
    movsd (%rax, %rcx, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rcx
    jmp .L_dot_loop

.L_dot_done:
    # xmm0 = dot(A[i], A[j])
    # C[i][j] is at &C[i][0] + j*8 = %r8 + %r10*8
    movsd (%r8, %r10, 8), %xmm1  # load C[i][j]

    # Compute alpha * dot
    mulsd %xmm6, %xmm0       # xmm0 = alpha * dot

    # Compute beta * C[i][j]
    mulsd %xmm7, %xmm1       # xmm1 = beta * C[i][j]

    # Add
    addsd %xmm1, %xmm0        # xmm0 = alpha*dot + beta*C[i][j]

    # Store back
    movsd %xmm0, (%r8, %r10, 8)

    # Next j
    incq %r10
    jmp .L_inner_loop

.L_next_i:
    # Next i
    incq %rbx
    jmp .L_outer_loop

.L_done:
    # Restore callee-saved registers
    popq %r11
    popq %r10
    popq %r9
    popq %r8
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size syrk, .-syrk
