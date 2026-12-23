    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B

    .section .rodata
    .align 8
.LC_inv3:
    .double 0.333333333333333314829616256247390992939472198486328125

jacobi1d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10

    movq %rdi, %r12      # r12 = tsteps
    movq %rsi, %r13      # r13 = n
    movq %rdx, %r14      # r14 = A
    movq %rcx, %r15      # r15 = B

    # Check if tsteps == 0
    cmpq $0, %r12
    jle .Ldone

    # Check if n < 3
    cmpq $3, %r13
    jl .Ldone

    # Number of interior points: n - 2
    movq %r13, %r11
    subq $2, %r11        # r11 = n - 2

    # Load 1/3.0
    movsd .LC_inv3(%rip), %xmm6

.Louter:
    # First half: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # i goes from 1 to n-2 (inclusive), total n-2 iterations

    lea 8(%r14), %rbx    # rbx = &A[1]
    lea 8(%r15), %rcx    # rcx = &B[1]
    movq %r11, %r10      # r10 = counter

.Lloop1:
    # A[i-1] is at rbx - 8
    # A[i] is at rbx
    # A[i+1] is at rbx + 8
    movsd -8(%rbx), %xmm0
    movsd (%rbx), %xmm1
    movsd 8(%rbx), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, (%rcx)

    addq $8, %rbx
    addq $8, %rcx
    decq %r10
    jnz .Lloop1

    # Second half: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    lea 8(%r15), %rcx    # rcx = &B[1]
    lea 8(%r14), %rbx    # rbx = &A[1]
    movq %r11, %r10      # r10 = counter

.Lloop2:
    # B[i-1] is at rcx - 8
    # B[i] is at rcx
    # B[i+1] is at rcx + 8
    movsd -8(%rcx), %xmm0
    movsd (%rcx), %xmm1
    movsd 8(%rcx), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, (%rbx)

    addq $8, %rbx
    addq $8, %rcx
    decq %r10
    jnz .Lloop2

    decq %r12
    jg .Louter

.Ldone:
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size jacobi1d, .-jacobi1d
