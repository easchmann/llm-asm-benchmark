    .section .rodata
.LC0:
    .double 0.33333333333333333333
    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12      # tsteps
    movq %rsi, %r13      # n
    movq %rdx, %r14      # A
    movq %rcx, %r15      # B

    movq %r13, %r9
    subq $1, %r9         # n-1 (loop limit, exclusive)

outer_loop:
    testq %r12, %r12
    jz done

    # Update B: B[i] = (A[i-1] + A[i] + A[i+1]) * 1/3
    movq $1, %r8         # i = 1
B_loop:
    cmpq %r9, %r8
    jge A_loop_setup
    movsd (%r14,%r8,8), %xmm0    # A[i]
    addsd -8(%r14,%r8,8), %xmm0  # A[i-1]
    addsd 8(%r14,%r8,8), %xmm0   # A[i+1]
    mulsd .LC0(%rip), %xmm0      # * 1/3
    movsd %xmm0, (%r15,%r8,8)    # B[i] = result
    incq %r8
    jmp B_loop

A_loop_setup:
    # Update A: A[i] = (B[i-1] + B[i] + B[i+1]) * 1/3
    movq $1, %r8         # i = 1
A_loop:
    cmpq %r9, %r8
    jge end_inner_loops
    movsd (%r15,%r8,8), %xmm0    # B[i]
    addsd -8(%r15,%r8,8), %xmm0  # B[i-1]
    addsd 8(%r15,%r8,8), %xmm0   # B[i+1]
    mulsd .LC0(%rip), %xmm0      # * 1/3
    movsd %xmm0, (%r14,%r8,8)    # A[i] = result
    incq %r8
    jmp A_loop

end_inner_loops:
    decq %r12
    jmp outer_loop

done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    leave
    ret
.size jacobi1d, .-jacobi1d
