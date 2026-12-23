.text
.globl spmv
.type spmv, @function

spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = nrows
    movq    %rsi, %r13          # r13 = rowptr
    movq    %rdx, %r14          # r14 = col
    movq    %rcx, %r15          # r15 = val
    movq    %r8,  %r10          # r10 = x
    movq    %r9,  %r11          # r11 = y

    xorl    %ebx, %ebx          # i = 0
.Louter:
    movq    (%r13, %rbx, 8), %rax       # start = rowptr[i]
    movq    8(%r13, %rbx, 8), %rcx      # end   = rowptr[i+1]

    xorpd   %xmm0, %xmm0       # acc0 = 0.0
    xorpd   %xmm1, %xmm1       # acc1 = 0.0

    movq    %rax, %rdx         # k = start
.Linner:
    # even iteration -> acc0
    movq    (%r14, %rdx, 8), %rsi       # col[k]
    movsd   (%r10, %rsi, 8), %xmm2      # x[col[k]]
    mulsd   (%r15, %rdx, 8), %xmm2      # val[k] * x[col[k]]
    addsd   %xmm2, %xmm0
    incq    %rdx
    cmpq    %rdx, %rcx
    jae     .Linner_done

    # odd iteration -> acc1
    movq    (%r14, %rdx, 8), %rsi       # col[k]
    movsd   (%r10, %rsi, 8), %xmm3      # x[col[k]]
    mulsd   (%r15, %rdx, 8), %xmm3      # val[k] * x[col[k]]
    addsd   %xmm3, %xmm1
    incq    %rdx
    cmpq    %rdx, %rcx
    jl      .Linner

.Linner_done:
    addsd   %xmm1, %xmm0       # sum = acc0 + acc1
    movsd   %xmm0, (%r11, %rbx, 8)  # y[i] = sum

    incq    %rbx
    cmpq    %rbx, %r12
    jl      .Louter

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
