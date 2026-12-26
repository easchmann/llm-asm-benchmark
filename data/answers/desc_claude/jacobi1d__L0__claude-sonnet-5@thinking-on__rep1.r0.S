    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # void jacobi1d(long tsteps, long n, double *A, double *B)
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r12        # r12 = tsteps
    movq %rsi, %r13        # r13 = n
    movq %rdx, %r14        # r14 = A
    movq %rcx, %r15        # r15 = B

    movsd .LC3(%rip), %xmm1   # xmm1 = 3.0 (kept for whole function, no calls made)

    xorq %rbx, %rbx        # rbx = t = 0
.Louter:
    cmpq %r12, %rbx
    jge .Ldone

    # inner loop 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0  for i = 1 .. n-2
    movq $1, %rax
    leaq -1(%r13), %rcx     # rcx = n-1  (exclusive upper bound for i)
.Linner1:
    cmpq %rcx, %rax
    jge .Linner1_done
    movsd -8(%r14,%rax,8), %xmm0   # A[i-1]
    addsd (%r14,%rax,8), %xmm0     # + A[i]
    addsd 8(%r14,%rax,8), %xmm0    # + A[i+1]
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r15,%rax,8)     # B[i] = ...
    incq %rax
    jmp .Linner1
.Linner1_done:

    # inner loop 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0  for i = 1 .. n-2
    movq $1, %rax
    leaq -1(%r13), %rcx     # rcx = n-1
.Linner2:
    cmpq %rcx, %rax
    jge .Linner2_done
    movsd -8(%r15,%rax,8), %xmm0   # B[i-1]
    addsd (%r15,%rax,8), %xmm0     # + B[i]
    addsd 8(%r15,%rax,8), %xmm0    # + B[i+1]
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r14,%rax,8)     # A[i] = ...
    incq %rax
    jmp .Linner2
.Linner2_done:

    incq %rbx
    jmp .Louter

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size jacobi1d, .-jacobi1d
