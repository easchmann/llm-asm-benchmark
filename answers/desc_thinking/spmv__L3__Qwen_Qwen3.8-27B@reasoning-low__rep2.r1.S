.code64
.globl spmv
.type spmv, @function
.text

spmv:
    push   rbp
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    push   r10
    push   r11

    mov    r12, [rsp+72]    # y (7th arg on stack)
    mov    r13, rdx         # rowptr
    mov    r14, rcx         # col
    mov    r15, r8          # val
    # r9 = x, rdi = nrows

    test   rdi, rdi
    je     .Ldone

.Lrow_loop:
    mov    rax, [r13]           # start = rowptr[i]
    mov    rcx, [r13+8]         # end   = rowptr[i+1]
    lea    r13, [r13+16]       # advance rowptr by 2 longs

    sub    rcx, rax             # nnz = end - start

    lea    r10, [r14 + rax*8]  # r10 = &col[start]
    lea    r11, [r15 + rax*8]  # r11 = &val[start]

    xorps  xmm0, xmm0           # accumulator = 0

    test   rcx, rcx
    je     .Lstore_result

.Lmain_loop:
    mov    rax, [r10]           # col index
    movsd  xmm1, [r9 + rax*8]   # x[col]
    movsd  xmm2, [r11]          # val
    mulsd  xmm1, xmm2           # val * x[col]
    addsd  xmm0, xmm1           # accumulate
    add    r10, 8
    add    r11, 8
    dec    rcx
    jnz    .Lmain_loop

.Lstore_result:
    movsd  [r12], xmm0         # y[i] = sum
    add    r12, 8

    dec    rdi
    jnz    .Lrow_loop

.Ldone:
    pop    r11
    pop    r10
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret

.size spmv, .-spmv
