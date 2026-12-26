    .text
    .globl atax
    .p2align 4

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V x86-64 calling convention:
#   %rdi = m
#   %rsi = n
#   %rdx = A
#   %rcx = x
#   %r8  = y
#   %r9  = tmp

atax:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    movq %rsp, %rbp

    # %rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp

    # Zero y[0..n-1]
    # xmm0 = 0.0
    xorps %xmm0, %xmm0

    movq %r8, %r10       # r10 = y
    xorq %rax, %rax      # rax = 0 (index j for y zeroing)
    .y_zero_loop:
    cmpq %rsi, %rax
    jge .y_zero_done
    movsd %xmm0, (%r10, %rax, 8)
    incq %rax
    jmp .y_zero_loop
    .y_zero_done:

    # Main computation:
    # for i = 0; i < m; i++
    #   tmp[i] = sum_j A[i*n+j] * x[j]
    #   for j = 0; j < n; j++
    #     y[j] += A[i*n+j] * tmp[i]

    xorq %r11, %r11      # r11 = i (outer loop counter)
    .outer_loop:
    cmpq %rdi, %r11
    jge .outer_done

    # Compute tmp[i] = dot product of row i of A and x
    # Row pointer: A[i*n]
    movq %r11, %r12
    imulq %rsi, %r12     # r12 = i * n
    leaq (%rdx, %r12, 8), %r13  # r13 = &A[i*n]

    # Dot product: sum over j of A[i*n + j] * x[j]
    xorps %xmm0, %xmm0   # accumulator = 0.0
    xorq %r14, %r14      # r14 = j

    .dot_product:
    cmpq %rsi, %r14
    jge .dot_done
    # Load A[i*n + j]
    movsd (%r13, %r14, 8), %xmm1
    # Load x[j]
    movsd (%rcx, %r14, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r14
    jmp .dot_product
    .dot_done:

    # Store tmp[i]
    movsd %xmm0, (%r9, %r11, 8)

    # Now y[j] += A[i*n+j] * tmp[i] for all j
    # tmp[i] is in %xmm0
    xorq %r14, %r14      # r14 = j
    .y_update:
    cmpq %rsi, %r14
    jge .y_update_done
    # Load A[i*n + j]
    movsd (%r13, %r14, 8), %xmm1
    # Multiply by tmp[i]
    mulsd %xmm0, %xmm1
    # Add to y[j]
    movsd (%r8, %r14, 8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r8, %r14, 8)
    incq %r14
    jmp .y_update
    .y_update_done:

    # Next i
    incq %r11
    jmp .outer_loop
    .outer_done:

    # Restore and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
