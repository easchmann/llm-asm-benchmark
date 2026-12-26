.globl spmv
.text

spmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdx, %rbx          # rowptr
    movq %rcx, %r12          # col
    movq %r8,  %r13          # val
    movq %r9,  %r14          # x

    # Fetch y from stack: at [rsp+8] after 5 pushes (8*5 + 8 = 48)
    movq 48(%rsp), %r15      # y

    # Outer loop setup: rsi = i = 0
    xorl %esi, %esi

.Lrow_loop:
    cmpq %rdi, %rsi          # i < nrows ?
    jge  .Ldone

    # Load rowptr[i] and rowptr[i+1]
    movq (%rbx,%rsi,8), %rcx    # start
    movq 8(%rbx,%rsi,8), %rdx   # end

    # Check if row is empty
    cmpq %rcx, %rdx
    je   .Lempty_row

    # Compute pointers to col[start] and val[start]
    leaq (%r12,%rcx,8), %r9     # col_ptr
    leaq (%r13,%rcx,8), %r10    # val_ptr

    # Initialize accumulator to 0.0
    xorpd %xmm0, %xmm0

    # Inner loop: k = start (in rcx), end in rdx
    movq %rcx, %r8              # k = start

.Linner_loop:
    cmpq %rdx, %r8              # k < end ?
    jge  .Lrow_done

    # Load col[k]
    movq (%r9), %rax            # col[k]
    # Load val[k]
    movsd (%r10), %xmm1
    # Load x[col[k]]
    movsd (%r14,%rax,8), %xmm2

    # Multiply and accumulate
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    # Increment pointers and counter
    addq $8, %r9
    addq $8, %r10
    incq %r8
    jmp  .Linner_loop

.Lrow_done:
    # Store result in y[i]
    movsd %xmm0, (%r15,%rsi,8)
    jmp  .Lnext_row

.Lempty_row:
    # y[i] = 0.0
    xorps %xmm0, %xmm0
    movsd %xmm0, (%r15,%rsi,8)

.Lnext_row:
    incq %rsi
    jmp  .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
