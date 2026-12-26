.text
.globl spmv
.type spmv, @function

spmv:
    push   rbp
    movq   rbp, rsp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15

    movq   r12, rdi          # r12 = nrows
    movq   r13, rdx          # r13 = rowptr
    movq   r14, rcx          # r14 = col
    movq   r15, r8           # r15 = val
    movq   r10, r9           # r10 = x
    movq   r11, [rbp+8]     # r11 = y

    xorl   ebx, ebx          # i = 0
.Louter:
    movq   rax, [r13 + rbx*8]       # start = rowptr[i]
    movq   rcx, [r13 + rbx*8 + 8]   # end   = rowptr[i+1]

    xorpd  xmm0, xmm0       # acc0 = 0.0
    xorpd  xmm1, xmm1       # acc1 = 0.0

    movq   rdx, rax         # k = start
.Linner:
    # even iteration -> acc0
    movq   rsi, [r14 + rdx*8]       # col[k]
    movsd  xmm2, [r10 + rsi*8]     # x[col[k]]
    mulsd  xmm2, [r15 + rdx*8]     # val[k] * x[col[k]]
    addsd  xmm0, xmm2
    incq   rdx
    cmpq   rdx, rcx
    jae    .Linner_done

    # odd iteration -> acc1
    movq   rsi, [r14 + rdx*8]       # col[k]
    movsd  xmm3, [r10 + rsi*8]     # x[col[k]]
    mulsd  xmm3, [r15 + rdx*8]     # val[k] * x[col[k]]
    addsd  xmm1, xmm3
    incq   rdx
    cmpq   rdx, rcx
    jl     .Linner

.Linner_done:
    addsd  xmm0, xmm1       # sum = acc0 + acc1
    movsd  [r11 + rbx*8], xmm0  # y[i] = sum

    incq   rbx
    cmpq   rbx, r12
    jl     .Louter

    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret

.size spmv, .-spmv
