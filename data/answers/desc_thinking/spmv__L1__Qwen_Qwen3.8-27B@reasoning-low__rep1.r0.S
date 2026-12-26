.text
.globl spmv
.type spmv, @function

spmv:
    push   rbp
    mov    rbp, rsp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15

    mov    r12, rdi          # r12 = nrows
    mov    r13, rdx          # r13 = rowptr
    mov    r14, rcx          # r14 = col
    mov    r15, r8           # r15 = val
    mov    r10, r9           # r10 = x
    mov    r11, [rbp+8]     # r11 = y

    xor    ebx, ebx          # i = 0
.Louter:
    mov    rax, [r13 + rbx*8]       # start = rowptr[i]
    mov    rcx, [r13 + rbx*8 + 8]   # end   = rowptr[i+1]

    xorpd  xmm0, xmm0       # acc0 = 0.0
    xorpd  xmm1, xmm1       # acc1 = 0.0

    mov    rdx, rax         # k = start
.Linner:
    # even iteration -> acc0
    mov    rsi, [r14 + rdx*8]       # col[k]
    movsd  xmm2, [r10 + rsi*8]     # x[col[k]]
    mulsd  xmm2, [r15 + rdx*8]     # val[k] * x[col[k]]
    addsd  xmm0, xmm2
    inc    rdx
    cmp    rdx, rcx
    jae    .Linner_done

    # odd iteration -> acc1
    mov    rsi, [r14 + rdx*8]       # col[k]
    movsd  xmm3, [r10 + rsi*8]     # x[col[k]]
    mulsd  xmm3, [r15 + rdx*8]     # val[k] * x[col[k]]
    addsd  xmm1, xmm3
    inc    rdx
    cmp    rdx, rcx
    jl     .Linner

.Linner_done:
    addsd  xmm0, xmm1       # sum = acc0 + acc1
    movsd  [r11 + rbx*8], xmm0  # y[i] = sum

    inc    rbx
    cmp    rbx, r12
    jl     .Louter

    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret

.size spmv, .-spmv
