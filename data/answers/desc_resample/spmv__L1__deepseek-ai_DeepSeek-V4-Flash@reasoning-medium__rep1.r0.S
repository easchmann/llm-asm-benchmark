    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Save callee-saved registers (rbx, r12-r15)
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load y pointer (7th argument, at 8(%rsp) initially, but after 5 pushes at 48(%rsp))
    movq 48(%rsp), %r10

    # Move arguments to callee-saved registers
    movq %rdi, %r12          # nrows
    movq %rdx, %r13          # rowptr
    movq %rcx, %r14          # col
    movq %r8, %r15           # val
    movq %r9, %rbx           # x

    # Initialize row index i = 0
    xorq %r11, %r11

.Lrow_loop:
    cmpq %r12, %r11
    jge .Ldone

    # Load rowptr[i] and rowptr[i+1]
    movq %r11, %rax
    shlq $3, %rax            # i * 8
    movq (%r13,%rax), %rcx   # k_start = rowptr[i]
    movq 8(%r13,%rax), %rdx  # k_end = rowptr[i+1]

    # Initialize sum = 0.0
    xorpd %xmm0, %xmm0

    # Set k = k_start
    movq %rcx, %rax

.Lnz_loop:
    cmpq %rdx, %rax
    jge .Lrow_end

    # Load col[k] and compute address for x[col[k]]
    movq (%r14,%rax,8), %r9  # j = col[k]
    movsd (%r15,%rax,8), %xmm1  # val[k]
    movsd (%rbx,%r9,8), %xmm2   # x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rax
    jmp .Lnz_loop

.Lrow_end:
    # Store sum to y[i]
    movq %r11, %rax
    shlq $3, %rax
    movsd %xmm0, (%r10,%rax)

    incq %r11
    jmp .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size spmv, .-spmv
