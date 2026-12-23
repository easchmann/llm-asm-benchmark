    .text
    .globl trmv
    .type trmv, @function

trmv:
    # %rdi = n, %rsi = L, %rdx = x, %rcx = y

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx      # rbx = n
    movq %rsi, %r12      # r12 = L
    movq %rdx, %r13      # r13 = x

    cmpq $0, %rbx
    je .L_ret

    xorl %r14d, %r14d    # r14 = i (outer loop counter)

.L_outer:
    xorps %xmm0, %xmm0   # sum = 0.0
    xorl %r15d, %r15d    # r15 = j (inner loop counter)
    # Precompute i*n for the base of L row
    movq %r14, %rax
    imulq %rbx, %rax     # rax = i * n
    shlq $3, %rax        # rax = (i * n) * 8, byte offset for start of row i

    # Now for each j from 0 to i:
    #   L[i*n + j] is at r12 + rax + j*8
    #   x[j] is at r13 + j*8
    #   Accumulate L[i*n + j] * x[j]

.L_inner:
    movsd (%r12, %rax), %xmm1
    movsd (%r13, %r15, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %rax        # Advance L pointer by 8 bytes
    incq %r15
    cmpq %r14, %r15
    jle .L_inner

    # Store y[i]
    movsd %xmm0, (%rcx, %r14, 8)

    incq %r14
    cmpq %rbx, %r14
    jl .L_outer

.L_ret:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size trmv, .-trmv
