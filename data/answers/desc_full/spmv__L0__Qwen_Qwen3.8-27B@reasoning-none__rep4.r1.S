    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Argument registers (System V AMD64 ABI):
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # %rd10 = y

    # We'll use:
    # %rax = i (current row index)
    # %rbx = start index (rowptr[i]) - callee-saved, need to push/pop
    # %r11 = end index (rowptr[i+1]) - caller-saved
    # %r12 = k (inner loop counter) - caller-saved
    # %xmm0 = accumulator s
    # %xmm1 = temp for product
    # %xmm2 = temp for val[k]
    # %r13 = col[k]
    # %r14 = not used, we can just use r13 directly

    # Save callee-saved registers we'll modify
    pushq %rbx
    pushq %r12

    # Initialize i = 0
    xorl %eax, %eax

.spmpv_outer:
    # Compare i with nrows
    cmpq %rdi, %rax
    jge .spmpv_done

    # Load rowptr[i] and rowptr[i+1]
    # rowptr is in %rdx, each element is 8 bytes
    # rowptr[i] is at [%rdx + %rax*8]
    # rowptr[i+1] is at [%rdx + %rax*8 + 8]
    movq (%rdx, %rax, 8), %rbx
    leaq 8(%rdx, %rax, 8), %r11
    movq (%r11), %r11  # r11 = rowptr[i+1]

    # Initialize s = 0.0
    xorpd %xmm0, %xmm0

    # If the row is empty (rowptr[i] == rowptr[i+1]), s remains 0
    cmpq %rbx, %r11
    je .spmpv_store_y

    # Inner loop: k from rowptr[i] to rowptr[i+1]-1
    movq %rbx, %r12                   # %r12 = k = rowptr[i]

.spmpv_inner_loop:
    # Load col[k]
    # col is in %rcx, col[k] at [%rcx + %r12*8]
    movq (%rcx, %r12, 8), %r13       # %r13 = col[k]

    # Load x[col[k]]
    # x is in %r9, x[col[k]] at [%r9 + %r13*8]
    movsd (%r9, %r13, 8), %xmm1      # %xmm1 = x[col[k]]

    # Load val[k]
    # val is in %r8, val[k] at [%r8 + %r12*8]
    movsd (%r8, %r12, 8), %xmm2      # %xmm2 = val[k]

    # Multiply and accumulate
    mulsd %xmm2, %xmm1                # %xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0                # %xmm0 += val[k] * x[col[k]]

    # Increment k
    incq %r12

    # Check if k < rowptr[i+1]
    cmpq %r11, %r12
    jl .spmpv_inner_loop               # Continue if k < rowptr[i+1]

.spmpv_store_y:
    # y[i] = s
    # y is in %rd10, y[i] at [%rd10 + %rax*8]
    movsd %xmm0, (%rd10, %rax, 8)

    # Increment i
    incq %rax

    jmp .spmpv_outer

.spmpv_done:
    popq %r12
    popq %rbx
    ret

    .size spmv, .-spmv
