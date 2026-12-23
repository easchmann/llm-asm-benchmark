.globl spmv
.text

spmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %rbx        # rbx = nrows
    movq %rdx, %r12        # r12 = rowptr
    movq %rcx, %r13        # r13 = col
    movq %r8, %r14         # r14 = val
    movq %r9, %r15         # r15 = x
    
    # Load y from stack: after 5 pushes (40 bytes) + return addr (8 bytes) = 48 bytes
    movq 48(%rsp), %r9     # r9 = y

    # Initialize loop variables
    movq %r12, %rsi        # rsi = rowptr (advancing pointer)
    xorl %edi, %edi        # i = 0 (row index)

.Louter_loop:
    cmpq %rbx, %rdi        # i >= nrows?
    jge .Ldone_out

    # Get rowptr[i] and rowptr[i+1]
    movq (%rsi), %r10      # start = rowptr[i]
    movq 8(%rsi), %r11     # end = rowptr[i+1]

    cmpq %r10, %r11
    je .Lempty_row

    # Initialize pointers for inner loop
    leaq (%r13,%r10,8), %rdx   # rdx = col + start
    leaq (%r14,%r10,8), %rcx   # rcx = val + start
    
    # Compute number of nonzeros: end - start
    subq %r10, %r11
    movq %r11, %rax            # rax = counter

    # Initialize accumulator
    xorpd %xmm0, %xmm0         # acc = 0.0

.Linner_loop:
    testq %rax, %rax
    jz .Lstore_acc

    # Process one nonzero
    movq (%rdx), %r11          # col_index
    movsd (%rcx), %xmm1        # a = val[j]
    movsd (%r15,%r11,8), %xmm2 # x[col_index]
    mulsd %xmm1, %xmm2         # a * x_val
    addsd %xmm2, %xmm0         # acc += a * x_val

    # Advance pointers and decrement counter
    addq $8, %rdx
    addq $8, %rcx
    decq %rax
    jmp .Linner_loop

.Lstore_acc:
    movsd %xmm0, (%r9,%rdi,8)  # y[i] = acc
    jmp .Lnext_row

.Lempty_row:
    movq $0, (%r9,%rdi,8)      # y[i] = 0.0

.Lnext_row:
    incq %rdi                  # i++
    addq $8, %rsi              # advance rowptr pointer
    jmp .Louter_loop

.Ldone_out:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
