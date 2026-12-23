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

    # Arguments: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, y at 16(%rbp)
    movq %rdi, %r12          # nrows
    movq %rdx, %r13          # rowptr
    movq %rcx, %r14          # col
    movq %r8, %rbx           # val
    movq 16(%rbp), %r15      # y
    # x remains in r9

    xorl %ecx, %ecx          # i = 0

.Lrow_loop:
    cmpq %r12, %rcx
    jge .Ldone

    # rowptr[i] and rowptr[i+1]
    movq (%r13,%rcx,8), %rax
    movq 8(%r13,%rcx,8), %rdx

    movq %rax, %rsi          # j = start
    xorpd %xmm0, %xmm0       # sum = 0.0

.Lnnz_loop:
    cmpq %rdx, %rsi
    jge .Lrow_end

    # sum += val[j] * x[col[j]]
    movq (%r14,%rsi,8), %rax # col[j]
    movsd (%rbx,%rsi,8), %xmm1   # val[j]
    movsd (%r9,%rax,8), %xmm2     # x[col[j]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rsi
    jmp .Lnnz_loop

.Lrow_end:
    movsd %xmm0, (%r15,%rcx,8)   # y[i] = sum

    incq %rcx
    jmp .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
