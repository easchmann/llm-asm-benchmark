.text
.globl atax
.type atax, @function

atax:
    # Arguments: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12   # m
    movq %rsi, %r13   # n
    movq %rdx, %r14   # A
    movq %rcx, %r15   # x

    # Step 1: tmp[i] = sum_j(A[i*n + j] * x[j])
    xorq %rbx, %rbx          # i = 0
.L1_outer:
    cmpq %r12, %rbx
    jge  .L1_done

    xorpd %xmm0, %xmm0       # sum = 0
    xorq  %rbp, %rbp         # j = 0

    # base address of row i: A + i*n
    movq  %r14, %rax
    movq  %rbx, %rdx
    imulq %r13, %rdx
    addq  %rdx, %rax

.L1_inner:
    cmpq %r13, %rbp
    jge  .L1_inner_done

    movsd (%rax,%rbp,8), %xmm1   # A[i*n+j]
    movsd (%r15,%rbp,8), %xmm2   # x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rbp
    jmp  .L1_inner

.L1_inner_done:
    movsd %xmm0, (%r9,%rbx,8)    # tmp[i] = sum
    incq  %rbx
    jmp   .L1_outer

.L1_done:

    # Step 2: y[i] = sum_j(A[j*n + i] * tmp[j])
    xorq %rbx, %rbx          # i = 0 (column index)
.L2_outer:
    cmpq %r13, %rbx
    jge  .L2_done

    xorpd %xmm0, %xmm0       # sum = 0
    xorq  %rbp, %rbp         # j = 0 (row index)

.L2_inner:
    cmpq %r12, %rbp
    jge  .L2_inner_done

    # address of A[j*n + i]
    movq  %r14, %rax
    movq  %rbp, %rdx
    imulq %r13, %rdx
    addq  %rdx, %rax
    addq  %rbx, %rax

    movsd (%rax), %xmm1          # A[j*n+i]
    movsd (%r9,%rbp,8), %xmm2    # tmp[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rbp
    jmp  .L2_inner

.L2_inner_done:
    movsd %xmm0, (%r8,%rbx,8)    # y[i] = sum
    incq  %rbx
    jmp   .L2_outer

.L2_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size atax, .-atax
