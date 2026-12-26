.globl spmv

spmv:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load base pointers into callee-saved registers
    movq %rdx, %rbx        # rbx = rowptr
    movq %rcx, %r12        # r12 = col
    movq %r8,  %r13        # r13 = val
    movq %r9,  %r15        # r15 = x

    # The y pointer is at [rsp+8] after 5 pushes (8 + 5*8 = 48)
    movq 48(%rsp), %r14    # r14 = y

    # Keep nrows in rsi (original ncols is no longer needed)
    movq %rdi, %rsi        # rsi = nrows

    # Use rdi as row index i
    xorq %rdi, %rdi        # i = 0

.L_row_loop:
    cmpq %rsi, %rdi        # i >= nrows?
    jge .L_done

    # Load start = rowptr[i], end = rowptr[i+1]
    movq (%rbx,%rdi,8), %rax      # start
    movq 8(%rbx,%rdi,8), %rcx     # end

    cmpq %rax, %rcx
    je .L_empty_row

    # Initialize sum = 0.0 in xmm0
    xorpd %xmm0, %xmm0

    # Inner loop counter: j = start
    movq %rax, %r10

.L_inner_loop:
    cmpq %rcx, %r10          # j >= end?
    jge .L_inner_done

    # Load col[j] into r8
    movq (%r12,%r10,8), %r8

    # Load val[j] into xmm1
    movsd (%r13,%r10,8), %xmm1

    # Load x[col[j]] into xmm2
    movsd (%r15,%r8,8), %xmm2

    # Multiply: val[j] * x[col[j]]
    mulsd %xmm2, %xmm1

    # Add to sum
    addsd %xmm1, %xmm0

    incq %r10
    jmp .L_inner_loop

.L_inner_done:
    # Store sum to y[i]
    movsd %xmm0, (%r14,%rdi,8)
    jmp .L_next_row

.L_empty_row:
    # y[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r14,%rdi,8)

.L_next_row:
    incq %rdi
    jmp .L_row_loop

.L_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
