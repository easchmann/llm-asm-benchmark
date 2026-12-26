# trmm: B <- alpha * A^T * B
# A is m x m unit lower triangular (row-major), B is m x n (row-major)
# Result B[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j]
#
# Calling convention (System V, x86-64):
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rdx = A (const double*)
#   rcx = B (double*)
#
# A[i*m + j] = element (i,j)
# B[i*n + j] = element (i,j)

    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Save callee-saved registers we'll use
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rbx

    # Set up a stack frame
    movq    %rsp, %rbp
    andq    $-16, %rsp       # Align stack to 16 bytes for SSE

    # Save alpha (double) on stack
    movsd   %xmm0, 0(%rsp)   # alpha is saved at rsp

    # Copy arguments to callee-saved registers
    movq    %rdi, %r12       # r12 = m
    movq    %rsi, %r13       # r13 = n
    movq    %rdx, %r14       # r14 = A pointer
    movq    %rcx, %r15       # r15 = B pointer

    # Precompute m*8 and n*8 for stride calculations
    movq    %r12, %r8
    salq    $3, %r8          # r8 = m * 8 (A stride)

    movq    %r13, %r9
    salq    $3, %r9          # r9 = n * 8 (B stride)

    # Loop over columns j = 0 .. n-1
    xorq    %rax, %rax       # rax = j

L_col_loop:
    cmpq    %rax, %r13
    jge     L_done

    # For this column j, compute all rows i
    # We'll iterate i from 0 to m-1
    # For each i: B[i*n + j] = alpha * sum_{k=i}^{m-1} A[k*m + i] * B[k*n + j]

    movq    %r12, %rcx       # rcx = i (will go from 0 to m-1)

L_i_loop:
    cmpq    %rcx, %r12
    jge     L_next_col

    # Compute sum for row i, column j
    # sum = sum_{k=i}^{m-1} A[k*m + i] * B[k*n + j]

    # Initialize accumulator
    xorpd   %xmm0, %xmm0

    # k goes from i (rcx) to m-1
    movq    %rcx, %r10       # r10 = k

    # Compute starting address for A: A[i*m + i]
    # offset = i*m + i
    movq    %rcx, %r11
    imulq   %r12, %r11       # r11 = i * m
    addq    %rcx, %r11       # r11 = i*m + i
    salq    $3, %r11         # r11 = (i*m + i) * 8
    leaq    (%r14, %r11), %r11  # r11 = &A[i*m + i]

    # Compute starting address for B: B[i*n + j]
    # offset = i*n + j
    movq    %rcx, %r11
    imulq   %r13, %r11       # r11 = i * n
    addq    %rax, %r11       # r11 = i*n + j
    salq    $3, %r11         # r11 = (i*n + j) * 8
    leaq    (%r15, %r11), %r11  # r11 = &B[i*n + j]

    # Now loop k from i to m-1
    # r11 points to A[k*m + i] and B[k*n + j] simultaneously
    # As k increments: A advances by m*8, B advances by n*8

    # Use separate pointers for A and B in this inner loop
    # r11 = current A pointer
    # Let's use rbx for B pointer
    movq    %r11, %rbx       # rbx = B pointer (currently at B[i*n + j])

L_k_loop:
    cmpq    %r10, %r12
    jge     L_k_done

    # Load A[k*m + i] and B[k*n + j]
    movsd   (%r11), %xmm1
    movsd   (%rbx), %xmm2

    # Multiply and accumulate
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # Increment pointers
    addq    %r8, %r11        # A += m*8
    addq    %r9, %rbx        # B += n*8

    # k++
    incq    %r10
    jmp     L_k_loop

L_k_done:
    # xmm0 = sum
    # Multiply by alpha
    movsd   0(%rsp), %xmm1
    mulsd   %xmm1, %xmm0

    # Store to B[i*n + j]
    # The B pointer rbx has been incremented m-i times from B[i*n+j]
    # We need to go back to B[i*n + j]
    # rbx currently = &B[i*n + j] + (m-i)*n*8
    # We need: &B[i*n + j] = rbx - (m-i)*n*8
    # (m-i) = r12 - rcx

    movq    %r12, %r11
    subq    %rcx, %r11       # r11 = m - i
    imulq   %r9, %r11        # r11 = (m-i) * n * 8
    subq    %r11, %rbx       # rbx = &B[i*n + j]

    movsd   %xmm0, (%rbx)

    # i++
    incq    %rcx
    jmp     L_i_loop

L_next_col:
    # j++
    incq    %rax
    jmp     L_col_loop

L_done:
    # Restore stack alignment
    movq    %rbp, %rsp

    # Restore callee-saved registers
    popq    %rbx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12

    ret

    .size trmm, .-trmm
