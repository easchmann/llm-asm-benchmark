    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 8(%rsp) = y (after 5 pushes, return address at 0)

    movq 8(%rsp), %r10   # y pointer

    # Zero out y array (length nrows)
    xorl %eax, %eax
.Lzero_loop:
    cmpq %rax, %rdi
    jle  .Lzero_done
    movq $0, (%r10,%rax,8)
    incq %rax
    jmp  .Lzero_loop
.Lzero_done:

    # i = 0
    xorl %r12d, %r12d
.Lrow_loop:
    cmpq %r12, %rdi
    jle  .Ldone

    # Get rowptr[i] and rowptr[i+1]
    movq (%rdx,%r12,8), %r13   # start index
    movq 8(%rdx,%r12,8), %r14  # end index

    # If empty row, skip
    cmpq %r13, %r14
    je   .Lnext_row

    # k = rowptr[i]
    movq %r13, %r15
.Lcol_loop:
    cmpq %r14, %r15
    jge  .Lnext_row

    # j = col[k]
    movq (%rcx,%r15,8), %rbx

    # y[i] += val[k] * x[j]
    movsd (%r8,%r15,8), %xmm0
    movsd (%r9,%rbx,8), %xmm1
    mulsd %xmm1, %xmm0
    addsd (%r10,%r12,8), %xmm0
    movsd %xmm0, (%r10,%r12,8)

    incq %r15
    jmp  .Lcol_loop

.Lnext_row:
    incq %r12
    jmp  .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size spmv, .-spmv
