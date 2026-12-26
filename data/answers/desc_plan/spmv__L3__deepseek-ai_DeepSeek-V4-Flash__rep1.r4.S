.globl spmv
.text

spmv:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments in callee-saved registers
    movq %rdi, %rbp      # nrows
    movq %rdx, %rbx      # rowptr
    movq %rcx, %r12      # col
    movq %r8,  %r13      # val
    movq %r9,  %r14      # x
    movq 56(%rsp), %r15  # y   (original stack + 8, but after 6 pushes = 48 bytes, so 8+48=56)

    xorq %rax, %rax      # row index i = 0

.Lrow_loop:
    cmpq %rbp, %rax
    jge .Ldone

    # i0 = rowptr[i]
    movq (%rbx,%rax,8), %rcx
    # i1 = rowptr[i+1]
    movq 8(%rbx,%rax,8), %rdx

    cmpq %rcx, %rdx
    je .Lempty_row

    # k = i0
    movq %rcx, %r11

    # scalar accumulator = 0.0
    xorpd %xmm0, %xmm0

    # scalar loop over nonzeros
.Ltail_loop:
    cmpq %rdx, %r11
    jge .Ltail_done
    # load col[k]
    movq (%r12,%r11,8), %r10
    # load val[k]
    movsd (%r13,%r11,8), %xmm1
    # multiply by x[col[k]]
    mulsd (%r14,%r10,8), %xmm1
    # accumulate
    addsd %xmm1, %xmm0
    incq %r11
    jmp .Ltail_loop

.Ltail_done:
    # store result in y[i]
    movsd %xmm0, (%r15,%rax,8)
    jmp .Lrow_next

.Lempty_row:
    movq $0, (%r15,%rax,8)

.Lrow_next:
    incq %rax
    jmp .Lrow_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
