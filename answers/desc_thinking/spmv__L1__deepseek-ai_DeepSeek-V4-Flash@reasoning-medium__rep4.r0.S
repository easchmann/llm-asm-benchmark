    .text
    .globl spmv
spmv:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %rbx          # rbx = nrows
    movq %rdx, %r12          # r12 = rowptr
    movq %rcx, %r13          # r13 = col
    movq %r8, %r14           # r14 = val
    movq %r9, %r15           # r15 = x
    movq 16(%rbp), %r10      # r10 = y

    xorq %r11, %r11          # i = 0

.L_outer_loop:
    cmpq %rbx, %r11
    jge .L_end

    # Load start and end indices for row i
    movq (%r12, %r11, 8), %rcx   # start = rowptr[i]
    movq 8(%r12, %r11, 8), %rdx  # end = rowptr[i+1]

    # Initialize sum = 0.0
    xorpd %xmm0, %xmm0

    # If start >= end, skip inner loop
    cmpq %rcx, %rdx
    jle .L_skip_inner

.L_inner_loop:
    # Load val[k] into xmm1
    movsd (%r14, %rcx, 8), %xmm1
    # Load col[k] into rax
    movq (%r13, %rcx, 8), %rax
    # Load x[col[k]] into xmm2
    movsd (%r15, %rax, 8), %xmm2
    # sum += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rcx
    cmpq %rcx, %rdx
    jg .L_inner_loop

.L_skip_inner:
    # Store result to y[i]
    movsd %xmm0, (%r10, %r11, 8)

    incq %r11
    jmp .L_outer_loop

.L_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
