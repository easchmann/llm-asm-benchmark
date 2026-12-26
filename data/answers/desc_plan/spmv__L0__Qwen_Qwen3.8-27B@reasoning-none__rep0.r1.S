	.text
	.globl spmv
	.type spmv, @function
spmv:
    # Arguments (System V, x86-64 Linux):
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # 8(%rsp) = y

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load y pointer from stack (7th arg, now at 40(%rsp) after 5 pushes)
    movq 40(%rsp), %r15

    # Save argument pointers in callee-saved registers
    movq %rdx, %r12      # rowptr
    movq %rcx, %r13      # col
    movq %r8,  %r14      # val
    movq %r9,  %rbx      # x
    movq %rdi, %r11      # nrows -> r11 (we'll use rax for loop counter i)

    # If nrows == 0, return immediately
    cmpq $0, %r11
    je .L_done

    # Outer loop: i = 0 to nrows-1
    movq $0, %rax
.L_outer:
    # Load row_start and row_end
    movq (%r12, %rax, 8), %r10     # r10 = row_start = rowptr[i]
    movq 8(%r12, %rax, 8), %r8     # r8 = row_end = rowptr[i+1]

    # Check if row is empty
    cmpq %r8, %r10
    je .L_store_zero

    # Initialize accumulator s = 0.0
    xorpd %xmm0, %xmm0

    # Inner loop: k from row_start to row_end-1
    movq %r10, %r9          # r9 = k (reusing r9 since x pointer is in rbx now)

.L_inner:
    # Load col[k]
    movq (%r13, %r9, 8), %rdx    # rdx = col[k]
    # Load x[col[k]]
    movsd (%rbx, %rdx, 8), %xmm1 # xmm1 = x[col[k]]
    # Load val[k]
    movsd (%r14, %r9, 8), %xmm2  # xmm2 = val[k]
    # Multiply and accumulate
    mulsd %xmm1, %xmm2           # xmm2 = val[k] * x[col[k]]
    addsd %xmm2, %xmm0           # s += product
    # Increment k
    addq $1, %r9
    cmpq %r8, %r9
    jl .L_inner

    # Store y[i] = s
    movsd %xmm0, (%r15, %rax, 8)
    jmp .L_next_row

.L_store_zero:
    # Empty row: y[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15, %rax, 8)

.L_next_row:
    # Increment i
    addq $1, %rax
    cmpq %r11, %rax
    jl .L_outer

.L_done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

	.size spmv, .-spmv
