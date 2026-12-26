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

    # Number of interior points to update: n - 2
    # We'll loop i from 1 to n-2 (inclusive), so count = n - 2
    movq %r13, %r11
    subq $2, %r11        # r11 = n - 2, the number of interior points

    # Load 1/3.0
    movsd .LC_inv3(%rip), %xmm6

.Louter:
    # First half: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # i goes from 1 to n-2
    # For each i: A[i-1] is at A + (i-1)*8, A[i] at A + i*8, A[i+1] at A + (i+1)*8
    # We can use a pointer to A[1] and walk through

    movq %r13, %rax
    decq %rax            # rax = n - 1, this is the count for the loop (i from 1 to n-2, that's n-2 iterations)
    # Actually, let me use a different approach:
    # Let's use a counter from 0 to n-3 (inclusive), where i = counter + 1

    movq %r13, %r11
    subq $2, %r11        # r11 = n - 2, number of iterations

    lea 8(%r14), %rbx    # rbx = &A[1]
    lea 8(%r15), %rcx    # rcx = &B[1]

    # We need to iterate n-2 times
    # i = 1: A[0], A[1], A[2] -> B[1]
    # i = 2: A[1], A[2], A[3] -> B[2]
    # ...
    # i = n-2: A[n-3], A[n-2], A[n-1] -> B[n-2]

    # Using a forward approach:
    # For i=1: A[i-1]=A[0] is at r14, A[i]=A[1] is at rbx, A[i+1]=A[2] is at rbx+8
    # So we need three pointers: A_ptr_minus, A_ptr, A_ptr_plus
    # Or we can just use the base and offset

    movq $1, %rax        # i = 1

.Lloop1:
    # A[i-1] = A + (i-1)*8
    # A[i] = A + i*8
    # A[i+1] = A + (i+1)*8
    # Since rbx = &A[1] = A + 8, and i starts at 1:
    # A[i-1] = rbx - 8
    # A[i] = rbx
    # A[i+1] = rbx + 8

    movsd -8(%rbx), %xmm0
    movsd (%rbx), %xmm1
    movsd 8(%rbx), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, (%rcx)

    addq $8, %rbx
    addq $8, %rcx
    incq %rax
    cmpq %r13, %rax      # compare with n-1, since we go up to i=n-2, we stop when i = n-1
    jl .Lloop1

    # Second half: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movq %r13, %r11
    subq $2, %r11        # r11 = n - 2, number of iterations

    lea 8(%r15), %rcx    # rcx = &B[1]
    lea 8(%r14), %rbx    # rbx = &A[1]
    movq $1, %rax        # i = 1

.Lloop2:
    # B[i-1] = rcx - 8
    # B[i] = rcx
    # B[i+1] = rcx + 8
    movsd -8(%rcx), %xmm0
    movsd (%rcx), %xmm1
    movsd 8(%rcx), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, (%rbx)

    addq $8, %rbx
    addq $8, %rcx
    incq %rax
    cmpq %r13, %rax
    jl .Lloop2

    decq %r12
    jg .Louter

.Ldone:
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size jacobi1d, .-jacobi1d
