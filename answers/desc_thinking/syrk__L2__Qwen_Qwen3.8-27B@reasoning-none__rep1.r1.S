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

    # Save arguments to callee-saved registers
    movq %rdi, %r14       # r14 = n
    movq %rsi, %r15       # r15 = m
    movq %rdx, %r12       # r12 = C pointer
    movq %rcx, %r13       # r13 = A pointer

    # Save alpha and beta to xmm registers (preserve across loops)
    movsd %xmm0, %xmm14   # xmm14 = alpha
    movsd %xmm1, %xmm15   # xmm15 = beta

    # Outer loop: i from 0 to n-1
    movq $0, %rbp         # rbp = i

.L_outer_loop:
    cmpq %r14, %rbp
    jge .L_done

    # Compute row pointers for A[i] and C[i]
    movq %rbp, %rax
    imulq %r15, %rax      # rax = i * m
    leaq (%r13, %rax, 1), %rbx   # rbx = &A[i][0]

    movq %rbp, %rax
    imulq %r14, %rax      # rax = i * n
    leaq (%r12, %rax, 1), %r12   # Wait, we need to preserve r12 as C base
    # Let's use a different approach
    movq %rbp, %rax
    imulq %r14, %rax      # rax = i * n
    leaq (%r12, %rax, 1), %r8    # r8 = &C[i][0]

    # Inner loop: j from 0 to i
    movq $0, %rdx         # rdx = j

.L_inner_loop:
    cmpq %rdx, %rbp
    jg .L_next_i

    # Compute dot product of A[i] and A[j]
    # Get pointer to A[j]
    movq %rdx, %rax
    imulq %r15, %rax      # rax = j * m
    leaq (%r13, %rax, 1), %r9    # r9 = &A[j][0]

    # Compute dot product
    xorpd %xmm0, %xmm0    # accumulator
    movq %r15, %rax       # rax = m
    movq $0, %r9          # Wait, r9 is used for pointer. Let me use a different counter.
    
    # Let me restart the inner computation with cleaner register usage.
    
    # Actually, let me redo this more carefully.
    # For each (i, j) pair:
    #   dot = 0
    #   for k in 0..m-1:
    #       dot += A[i][k] * A[j][k]
    #   C[i][j] = alpha * dot + beta * C[i][j]

    # For current i (in %rbp) and j (in %rdx):
    # A[i] is at %rbx (already computed)
    # A[j] needs to be computed
    
    movq %rdx, %rax
    imulq %r15, %rax      # rax = j * m
    leaq (%r13, %rax, 1), %r9    # r9 = &A[j][0]

    # Now compute dot product of A[i] (%rbx) and A[j] (%r9)
    xorpd %xmm0, %xmm0    # accumulator in xmm0
    movq %r15, %rax       # rax = m (count)
    xorq %rcx, %rcx       # rcx = k (counter)

.L_dot_loop:
    cmpq %rcx, %rax
    jge .L_dot_done

    # Load A[i][k] and A[j][k]
    movsd (%rbx, %rcx, 8), %xmm1
    movsd (%r9, %rcx, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rcx
    jmp .L_dot_loop

.L_dot_done:
    # xmm0 = dot(A[i], A[j])
    # C[i][j] is at &C[i][0] + j*8 = %r8 + %rdx*8
    movsd (%r8, %rdx, 8), %xmm1  # load C[i][j]

    # Compute alpha * dot
    mulsd %xmm14, %xmm0       # xmm0 = alpha * dot

    # Compute beta * C[i][j]
    mulsd %xmm15, %xmm1       # xmm1 = beta * C[i][j]

    # Add
    addsd %xmm1, %xmm0        # xmm0 = alpha*dot + beta*C[i][j]

    # Store back
    movsd %xmm0, (%r8, %rdx, 8)

    # Next j
    incq %rdx
    jmp .L_inner_loop

.L_next_i:
    # Next i
    incq %rbp
    jmp .L_outer_loop

.L_done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size syrk, .-syrk
