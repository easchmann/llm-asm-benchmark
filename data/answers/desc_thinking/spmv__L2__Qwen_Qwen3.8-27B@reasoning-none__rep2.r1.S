    .text
    .globl spmv
    .type spmv, @function
    .cfi_startproc

spmv:
    # Inputs:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # [rsp+8] = y

    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rsp, %rbp
    .cfi_adjust_cfa_offset 72
    .cfi_offset 64, -8
    .cfi_offset 63, -16
    .cfi_offset 12, -24
    .cfi_offset 13, -32
    .cfi_offset 14, -40
    .cfi_offset 15, -48

    # Load y from stack. At entry, [rsp] was rbp, [rsp+8] was rbx, [rsp+16] was r12,
    # [rsp+24] was r13, [rsp+32] was r14, [rsp+40] was r15, [rsp+48] was y.
    # After 6 pushes, rsp has decreased by 48, so y is at rsp+48.
    # Since rbp = rsp after movq %rsp, %rbp, y is at 48(%rbp).
    movq 48(%rbp), %rbx    # rbx = y

    # Set up pointers:
    movq %rdx, %r12       # r12 = rowptr
    movq %rcx, %r13       # r13 = col
    movq %r8,  %r14       # r14 = val
    movq %r9,  %r15       # r15 = x

    # Outer loop: iterate over rows
    xorq %rcx, %rcx       # rcx = i = 0 (row index)

outer_loop:
    # Check if i >= nrows
    cmpq %rdi, %rcx
    jge outer_loop_end

    # Compute start and end for row i
    # start = rowptr[i]
    # end = rowptr[i+1]
    movq (%r12,%rcx,8), %rax    # rax = rowptr[i]
    movq 8(%r12,%rcx,8), %r8    # r8 = rowptr[i+1]
    # rax = start, r8 = end

    # Initialize sum = 0.0
    xorpd %xmm0, %xmm0           # xmm0 = 0.0

    # Inner loop: iterate over nonzeros in row i
    movq %rax, %rdx              # rdx = j = start
inner_loop:
    # Check if j >= end
    cmpq %r8, %rdx
    jge inner_loop_end

    # col_idx = col[j]
    movq (%r13,%rdx,8), %rax    # rax = col[j]

    # Accumulate: sum += val[j] * x[col_idx]
    movsd (%r14,%rdx,8), %xmm1  # xmm1 = val[j]
    movsd (%r15,%rax,8), %xmm2  # xmm2 = x[col_idx]
    mulsd %xmm2, %xmm1           # xmm1 = val[j] * x[col_idx]
    addsd %xmm1, %xmm0           # xmm0 += val[j] * x[col_idx]

    incq %rdx
    jmp inner_loop

inner_loop_end:
    # y[i] = sum
    movsd %xmm0, (%rbx,%rcx,8)

    incq %rcx
    jmp outer_loop

outer_loop_end:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .cfi_endproc
    .size spmv, .-spmv
