    .file   "atax.S"
    .globl  atax
    .type   atax, @function

    .text
    .p2align 4

atax:
    # System V ABI:
    #   %rdi = m
    #   %rsi = n
    #   %rdx = A
    #   %rcx = x
    #   %r8  = y
    #   %r9  = tmp

    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    movq    %rdi, %rbx      # rbx = m
    movq    %rsi, %r12      # r12 = n
    movq    %rdx, %r13      # r13 = A
    movq    %rcx, %r14      # r14 = x
    movq    %r8,  %r15      # r15 = y
    movq    %r9,  %rbp      # rbp = tmp

    # Step 1: Zero out y[0..n-1]
    # Use a simple loop
    xorl    %eax, %eax            # eax = 0 (index)
    cmpq    %r12, %rax
    jge     .L_zero_done

.L_zero_loop:
    # Store 0.0 to y[eax]
    # We can use: movsd with a zeroed xmm
    # Precompute zero in xmm1
    xorps   %xmm1, %xmm1
    movsd   %xmm1, (%r15,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jl      .L_zero_loop
.L_zero_done:

    # Step 2: Main loop over rows
    xorl    %eax, %eax            # eax = i (row index), start at 0
    cmpq    %rbx, %rax
    jge     .L_final_done

.L_row_loop:
    # Compute pointer to row i of A: A + i * n * 8
    # Use r8 as a temporary for i * n * 8
    movq    %r12, %r8
    imulq   %rax, %r8             # r8 = i * n
    leaq    (%r13,%r8,8), %r8     # r8 = pointer to A[i][0]

    # Compute dot product: sum = 0; for j=0..n-1: sum += A[i][j] * x[j]
    # r8 = row pointer
    # r14 = x pointer
    # r12 = n
    # Use xmm0 for accumulator, ecx as j index (but ecx is caller-saved, we can use it)
    xorps   %xmm0, %xmm0          # sum = 0.0
    xorl    %ecx, %ecx            # ecx = j = 0
    cmpq    %r12, %rcx
    jge     .L_dot_done

.L_dot_loop:
    # Load A[i][j]: at (r8 + ecx*8)
    # Load x[j]: at (r14 + ecx*8)
    movsd   (%r8,%rcx,8), %xmm1   # xmm1 = A[i][j]
    mulsd   (%r14,%rcx,8), %xmm1  # xmm1 = A[i][j] * x[j]
    addsd   %xmm1, %xmm0          # sum += A[i][j] * x[j]
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .L_dot_loop
.L_dot_done:

    # Store tmp[i] = sum
    movsd   %xmm0, (%rbp,%rax,8)

    # Now compute y[j] += A[i][j] * tmp[i] for j=0..n-1
    # xmm0 still holds tmp[i] (it hasn't been clobbered)
    # But let's reload to be safe since addsd might have affected it... no, addsd %xmm1, %xmm0 only modifies xmm0, and xmm1 was the product. So xmm0 = sum = tmp[i]. Good.
    # r8 = row pointer (still valid)
    # r15 = y pointer
    xorl    %ecx, %ecx            # j = 0
    cmpq    %r12, %rcx
    jge     .L_next_row

.L_col_loop:
    # A[i][j] at (r8 + ecx*8)
    # y[j] at (r15 + ecx*8)
    movsd   (%r8,%rcx,8), %xmm1   # xmm1 = A[i][j]
    mulsd   %xmm0, %xmm1          # xmm1 = A[i][j] * tmp[i]
    movsd   (%r15,%rcx,8), %xmm2  # load y[j]
    addsd   %xmm1, %xmm2          # xmm2 = y[j] + A[i][j] * tmp[i]
    movsd   %xmm2, (%r15,%rcx,8)  # store back
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .L_col_loop

.L_next_row:
    incq    %rax
    cmpq    %rbx, %rax
    jl      .L_row_loop

.L_final_done:
    # Epilogue
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size atax, .-atax
