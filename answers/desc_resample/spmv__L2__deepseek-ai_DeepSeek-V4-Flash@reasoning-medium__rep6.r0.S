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
    movq %rdi, %r12        # nrows
    movq %rdx, %r13        # rowptr
    movq %rcx, %r14        # col
    movq %r8, %r15         # val
    movq %r9, %rbx         # x
    movq 16(%rbp), %r11    # y (first stack argument)

    xorq %r8, %r8          # i = 0
.Lrow_loop:
    cmpq %r12, %r8
    jge .Ldone

    # compute start and end for row i
    leaq (%r13,%r8,8), %r9   # &rowptr[i]
    movq (%r9), %rsi          # start
    movq 8(%r9), %rdi         # end

    # sum = 0.0
    xorps %xmm0, %xmm0

    movq %rsi, %r10           # k = start
    cmpq %rdi, %r10
    jge .Lend_row

.Lnz_loop:
    # load col[k]
    leaq (%r14,%r10,8), %rcx  # &col[k]
    movq (%rcx), %rax         # idx = col[k]

    # load x[idx]
    shlq $3, %rax
    movsd (%rbx,%rax), %xmm1  # x[idx]

    # load val[k]
    movsd (%r15,%r10,8), %xmm2 # val[k]

    # sum += val[k] * x[idx]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r10
    cmpq %rdi, %r10
    jl .Lnz_loop

.Lend_row:
    # y[i] = sum
    movq %r8, %rax
    shlq $3, %rax
    movsd %xmm0, (%r11,%rax)

    incq %r8
    jmp .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
