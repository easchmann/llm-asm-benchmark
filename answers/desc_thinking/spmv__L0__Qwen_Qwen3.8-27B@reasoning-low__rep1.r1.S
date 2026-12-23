    .text
    .globl spmv
    .type spmv, @function
spmv:
    # System V x86-64:
    #   %rdi = nrows, %rsi = ncols, %rdx = rowptr, %rcx = col
    #   %r8  = val,    %r9  = x,      8(%rsp) = y

    movq  8(%rsp), %r11           # r11 = y
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdx, %r12              # r12 = rowptr
    movq  %rcx, %r13              # r13 = col
    movq  %r8,  %r14              # r14 = val
    movq  %r9,  %r15              # r15 = x
    # %rdi = nrows, %r11 = y

    xorq  %rcx, %rcx              # i = 0

.Louter:
    cmpq  %rcx, %rdi
    jge   .Ldone

    movq  (%r12, %rcx, 8), %rax   # start = rowptr[i]
    movq  8(%r12, %rcx, 8), %rdx  # end   = rowptr[i+1]
    vxorpd %xmm0, %xmm0, %xmm0   # s = 0.0

.Linner:
    cmpq  %rax, %rdx
    jge   .Lstore
    movq  (%r13, %rax, 8), %r8    # col[k]
    movsd (%r15, %r8, 8), %xmm1   # x[col[k]]
    movsd (%r14, %rax, 8), %xmm2  # val[k]
    vmulpd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq  $1, %rax
    jmp   .Linner

.Lstore:
    movsd %xmm0, (%r11, %rcx, 8)  # y[i] = s
    addq  $1, %rcx
    jmp   .Louter

.Ldone:
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    ret
    .size spmv, .-spmv
