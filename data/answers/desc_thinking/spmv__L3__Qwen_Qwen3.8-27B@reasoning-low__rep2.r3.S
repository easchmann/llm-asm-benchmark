.code64
.text
.globl spmv
.type spmv, @function

spmv:
    pushq  rbp
    pushq  rbx
    pushq  r12
    pushq  r13
    pushq  r14
    pushq  r15
    pushq  r11

    movq   r12, r9           # r12 = x
    movq   r13, rdx          # r13 = rowptr
    movq   r14, rcx          # r14 = col
    movq   r15, r8           # r15 = val
    movq   r11, [rsp+64]    # r11 = y (7th arg on stack)

    testq  rdi, rdi
    je     .Ldone

.Lrow_loop:
    movq   rax, [r13]           # rax = rowptr[i] = start
    movq   rcx, [r13+8]         # rcx = rowptr[i+1] = end
    addq   r13, $16             # r13 += 2 * sizeof(long)

    subq   rcx, rax             # rcx = nnz

    leaq   rbx, [r14 + rax*8]  # rbx = &col[start]
    leaq   rsi, [r15 + rax*8]  # rsi = &val[start]

    xorps  xmm0, xmm0           # accumulator = 0.0

    testq  rcx, rcx
    je     .Lstore_result

.Linner_loop:
    movq   rax, [rbx]           # rax = column index
    movsd  xmm1, [r12 + rax*8] # xmm1 = x[col]
    mulsd  xmm1, [rsi]          # xmm1 *= val
    addsd  xmm0, xmm1           # accumulate
    addq   rbx, $8
    addq   rsi, $8
    decq   rcx
    jnz    .Linner_loop

.Lstore_result:
    movsd  [r11], xmm0          # y[i] = accumulator
    addq   r11, $8

    decq   rdi
    jnz    .Lrow_loop

.Ldone:
    popq   r11
    popq   r15
    popq   r14
    popq   r13
    popq   r12
    popq   rbx
    popq   rbp
    ret

.size spmv, .-spmv
