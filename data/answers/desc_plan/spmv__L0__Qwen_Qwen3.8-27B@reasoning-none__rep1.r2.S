.text
.globl spmv
.type spmv, @function

spmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14

    # System V AMD64 ABI:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 7th argument (y) is on the stack

    # After 5 pushes, RSP has moved by 40 bytes.
    # Original RSP is at current RSP + 40.
    # The 7th argument is at [original_rsp + 8] = [rsp + 40 + 8] = [rsp + 48]
    movq  48(%rsp), %rbp        # %rbp = y pointer

    # %rbx will be used as the row index i
    xorl  %ebx, %ebx            # i = 0

    # Check if nrows <= 0 (defensive, though problem says >= 1)
    cmpq  $0, %rdi
    jle   .Ldone

.Louter:
    # Load rowptr[i] and rowptr[i+1]
    # %rdx = rowptr base
    # %rbx = i
    leaq  (%rdx,%rbx,8), %r12   # %r12 = &rowptr[i]
    movq  (%r12), %r13          # %r13 = k_start = rowptr[i]
    movq  8(%r12), %r14         # %r14 = k_end   = rowptr[i+1]

    # If row is empty (k_start == k_end), store 0.0
    cmpq  %r13, %r14
    je    .Lstore_zero

    # Set up pointers for the inner loop
    # %rcx = col base, %r8 = val base, %r9 = x base
    leaq  (%rcx,%r13,8), %r12   # %r12 = &col[k_start]
    leaq  (%r8,%r13,8),  %r13   # %r13 = &val[k_start]
    leaq  (%r8,%r14,8),  %r14   # %r14 = &val[k_end] (sentinel)

    # Initialize sum accumulator
    vxorpd %xmm0, %xmm0, %xmm0  # sum = 0.0

.Linner:
    # Loop while %r13 (val pointer) != %r14 (val end pointer)
    cmpq  %r13, %r14
    je    .Linner_done

    # Load column index: col[k]
    movq  (%r12), %rax          # %rax = col[k]

    # Load x[col[k]]
    leaq  (%r9,%rax,8), %rax    # %rax = &x[col[k]]
    movsd (%rax), %xmm1         # %xmm1 = x[col[k]]

    # Load val[k]
    movsd (%r13), %xmm2         # %xmm2 = val[k]

    # Multiply
    vmulsd %xmm1, %xmm2, %xmm2  # %xmm2 = val[k] * x[col[k]]

    # Accumulate
    vaddsd %xmm0, %xmm2, %xmm0  # sum += val[k] * x[col[k]]

    # Advance pointers
    addq  $8, %r12              # col_ptr += 1
    addq  $8, %r13              # val_ptr += 1

    jmp   .Linner

.Linner_done:
    # Store result to y[i]
    movsd %xmm0, (%rbp,%rbx,8)

    # Next row
    incq  %rbx
    cmpq  %rbx, %rdi
    jl    .Louter
    jmp   .Ldone

.Lstore_zero:
    # Store 0.0 to y[i]
    vxorpd %xmm0, %xmm0, %xmm0
    movsd  %xmm0, (%rbp,%rbx,8)

    # Next row
    incq  %rbx
    cmpq  %rbx, %rdi
    jl    .Louter
    jmp   .Ldone

.Ldone:
    vzeroupper
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

.size spmv, .-spmv
