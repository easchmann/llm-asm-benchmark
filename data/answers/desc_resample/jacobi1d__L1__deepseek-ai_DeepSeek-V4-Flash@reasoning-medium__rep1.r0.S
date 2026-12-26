    .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # tsteps
    movq %rsi, %r12          # n
    movq %rdx, %r13          # A
    movq %rcx, %r14          # B

    leaq -2(%r12), %r15      # m = n - 2

    testq %rbx, %rbx
    jz .Lend

.Louter:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3  for i=1..m
    movq $1, %r8
.Lloop1:
    movsd -8(%r13,%r8,8), %xmm0   # A[i-1]
    addsd (%r13,%r8,8), %xmm0     # + A[i]
    addsd 8(%r13,%r8,8), %xmm0    # + A[i+1]
    mulsd .Lone_third(%rip), %xmm0
    movsd %xmm0, (%r14,%r8,8)     # B[i]
    incq %r8
    cmpq %r15, %r8
    jle .Lloop1

    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3  for i=1..m
    movq $1, %r8
.Lloop2:
    movsd -8(%r14,%r8,8), %xmm0   # B[i-1]
    addsd (%r14,%r8,8), %xmm0     # + B[i]
    addsd 8(%r14,%r8,8), %xmm0    # + B[i+1]
    mulsd .Lone_third(%rip), %xmm0
    movsd %xmm0, (%r13,%r8,8)     # A[i]
    incq %r8
    cmpq %r15, %r8
    jle .Lloop2

    decq %rbx
    jnz .Louter

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.align 8
.Lone_third:
    .double 0.3333333333333333
.size jacobi1d, .-jacobi1d
