    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Arguments (System V AMD64 ABI):
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # [rsp] = y

    # Save callee-saved registers
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx

    # After 6 pushes (48 bytes), y is at [rsp+48]
    movq 48(%rsp), %r12      # r12 = y

    # Move input pointers to callee-saved registers
    movq %rdx, %r13          # r13 = rowptr
    movq %rcx, %r14          # r14 = col
    movq %r8, %r15           # r15 = val
    movq %r9, %rbx           # rbx = x

    # rdi = nrows (keep in rdi)
    xorl %r10d, %r10d        # r10 = i (row index)

    # Check if nrows is 0 (though spec says at least 1)
    testq %rdi, %rdi
    jle .Lend

.Louter_loop:
    # Load start and end for current row
    movq (%r13, %r10, 8), %rax       # rax = rowptr[i] = start
    movq 8(%r13, %r10, 8), %r11     # r11 = rowptr[i+1] = end

    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0

    # rax = k (inner loop counter), starts at start
    # Check if start >= end (empty row)
    cmpq %r11, %rax
    jge .Lstore_y

.Linner_loop:
    # Load column index: col[k]
    movq (%r14, %rax, 8), %rcx       # rcx = col[k]

    # Load x[col[k]] into xmm1
    movsd (%rbx, %rcx, 8), %xmm1

    # Multiply by val[k]
    mulsd (%r15, %rax, 8), %xmm1

    # Add to sum
    addsd %xmm1, %xmm0

    # Increment k
    incq %rax

    # Check loop condition
    cmpq %r11, %rax
    jl .Linner_loop

.Lstore_y:
    # Store result: y[i] = sum
    movsd %xmm0, (%r12, %r10, 8)

    # Increment row index
    incq %r10

    # Check outer loop condition
    cmpq %rdi, %r10
    jl .Louter_loop

.Lend:
    # Epilogue: restore callee-saved registers
    popq %rbx
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp

    ret
    .size spmv, .-spmv
