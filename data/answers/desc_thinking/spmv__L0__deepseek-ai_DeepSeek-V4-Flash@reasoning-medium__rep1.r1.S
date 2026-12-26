    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # nrows
    movq %rdx, %rbx          # rowptr
    movq %rcx, %r13          # col
    movq %r8, %r14           # val
    movq %r9, %r15           # x
    movq 56(%rsp), %rbp      # y

    testq %r12, %r12
    jle .Lreturn

    xorl %edi, %edi          # i = 0

.Lrow:
    movq (%rbx,%rdi,8), %rsi     # k = rowptr[i]
    movq 8(%rbx,%rdi,8), %rcx    # end = rowptr[i+1]

    xorpd %xmm0, %xmm0           # sum = 0.0

    cmpq %rsi, %rcx
    jbe .Lstore

.Lelements:
    movq (%r13,%rsi,8), %rdx     # col[k]
    movsd (%r15,%rdx,8), %xmm1   # x[col[k]]
    mulsd (%r14,%rsi,8), %xmm1   # *= val[k]
    addsd %xmm1, %xmm0

    incq %rsi
    cmpq %rsi, %rcx
    ja .Lelements

.Lstore:
    movsd %xmm0, (%rbp,%rdi,8)   # y[i] = sum
    incq %rdi
    cmpq %rdi, %r12
    jne .Lrow

.Lreturn:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size spmv, .-spmv
