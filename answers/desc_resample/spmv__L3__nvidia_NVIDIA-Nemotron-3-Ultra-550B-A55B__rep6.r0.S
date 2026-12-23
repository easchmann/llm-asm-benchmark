.section .text
.globl spmv
.type spmv, @function
spmv:
    # Load y (7th argument) from stack
    movq 8(%rsp), %r11          # y = 7th argument
    # Save callee-saved RBX (will hold nrows)
    pushq %rbx
    movq %rdi, %rbx             # nrows

    # Register assignment:
    # RBX = nrows
    # RDX = rowptr
    # RCX = col
    # R8  = val
    # R9  = x
    # R11 = y
    # RAX = row index i
    xorq %rax, %rax             # i = 0

.Louter:
    cmpq %rbx, %rax
    jge .Lend                   # if i >= nrows, done

    # start = rowptr[i], end = rowptr[i+1]
    movq (%rdx,%rax,8), %rdi    # start
    movq 8(%rdx,%rax,8), %rsi   # end

    xorpd %xmm0, %xmm0          # sum = 0.0
    cmpq %rdi, %rsi
    jle .Lstore                 # empty row

.Linner:
    movq (%rcx,%rdi,8), %r10    # col[j]
    movsd (%r8,%rdi,8), %xmm1   # val[j]
    movsd (%r9,%r10,8), %xmm2   # x[col[j]]
    mulsd %xmm2, %xmm1          # val[j] * x[col[j]]
    addsd %xmm1, %xmm0          # sum += ...
    incq %rdi
    cmpq %rdi, %rsi
    jne .Linner

.Lstore:
    movsd %xmm0, (%r11,%rax,8)  # y[i] = sum
    incq %rax
    jmp .Louter

.Lend:
    popq %rbx
    ret
.size spmv, .-spmv
