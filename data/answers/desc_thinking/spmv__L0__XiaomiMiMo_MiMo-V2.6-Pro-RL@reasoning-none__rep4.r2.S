.globl spmv
.text
spmv:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x, y on stack
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rsp, %rbp

    # After 6 pushes, y originally was at 8(%rsp) at entry (return addr at 0(%rsp))
    # After push %rbp, y at 16(%rsp)
    # After push %rbx, y at 24(%rsp)
    # After push %r12, y at 32(%rsp)
    # After push %r13, y at 40(%rsp)
    # After push %r14, y at 48(%rsp)
    # After push %r15, y at 56(%rsp)
    movq 56(%rsp), %r15    # r15 = y

    movq %rdx, %r12        # r12 = rowptr
    movq %rcx, %r13        # r13 = col
    movq %r8,  %r14        # r14 = val
    # r9 stays as x

    xorq %rbx, %rbx        # rbx = i = 0

.Louter:
    cmpq %rdi, %rbx
    jge .Ldone

    movq 0(%r12,%rbx,8), %rsi   # rsi = rowptr[i]     (rsi ncols no longer used)
    movq 8(%r12,%rbx,8), %r10   # r10 = rowptr[i+1]

    xorpd %xmm0, %xmm0     # s = 0.0

    movq %rsi, %r11        # k = rowptr[i]
.Linner:
    cmpq %r10, %r11
    jge .Lstore

    movq 0(%r13,%r11,8), %rax   # rax = col[k]
    vmovsd 0(%r14,%r11,8), %xmm1   # val[k]
    vmovsd 0(%r9,%rax,8), %xmm2    # x[col[k]]
    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    incq %r11
    jmp .Linner

.Lstore:
    vmovsd %xmm0, 0(%r15,%rbx,8)
    incq %rbx
    jmp .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
