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
    push   r11

    mov    r12, r9          # r12 = x
    mov    r13, rdx         # r13 = rowptr
    mov    r14, rcx         # r14 = col
    mov    r15, r8          # r15 = val
    mov    r11, [rsp+64]   # r11 = y (7th arg on stack)

    test   rdi, rdi
    je     .Ldone

.Lrow_loop:
    mov    rax, [r13]            # rax = rowptr[i] = start
    mov    rcx, [r13+8]          # rcx = rowptr[i+1] = end
    add    r13, 16               # r13 += 2 * sizeof(long)

    sub    rcx, rax              # rcx = nnz

    lea    rbx, [r14 + rax*8]   # rbx = &col[start]
    lea    rsi, [r15 + rax*8]   # rsi = &val[start]

    xorps  xmm0, xmm0            # accumulator = 0.0

    test   rcx, rcx
    je     .Lstore_result

.Linner_loop:
    mov    rax, [rbx]            # rax = column index
    movsd  xmm1, [r12 + rax*8]  # xmm1 = x[col]
    mulsd  xmm1, [rsi]           # xmm1 *= val
    addsd  xmm0, xmm1            # accumulate
    add    rbx, 8
    add    rsi, 8
    dec    rcx
    jnz    .Linner_loop

.Lstore_result:
    movsd  [r11], xmm0          # y[i] = accumulator
    add    r11, 8

    dec    rdi
    jnz    .Lrow_loop

.Ldone:
    pop    r11
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret

.size spmv, .-spmv
