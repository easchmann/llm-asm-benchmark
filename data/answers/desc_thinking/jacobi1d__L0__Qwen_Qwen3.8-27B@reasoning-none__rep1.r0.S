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
    .long 0
    .double 3.0
    .double 1.0 / 3.0

jacobi1d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rdi, %r12      # r12 = tsteps
    movq %rsi, %r13      # r13 = n
    movq %rdx, %r14      # r14 = A
    movq %rcx, %r15      # r15 = B
    lea 8(%r14), %rbx    # rbx = A + 8 (A[1])

    # Check if tsteps == 0 (though spec says at least 1, be safe)
    cmpq $0, %r12
    jle .Ldone

    # Check if n < 3 (no interior points)
    cmpq $3, %r13
    jl .Ldone

    movsd .LC0(%rip), %xmm6   # 1/3.0

.Louter:
    # First half: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # Loop over i = 1 to n-2
    movq %r13, %rax
    decq %rax              # rax = n - 1
    decq %rax              # rax = n - 2
    # We need to iterate i from 1 to n-2 inclusive, so count = n - 2
    # But we're using a pointer approach. Let's use a counter.
    movq %r13, %rax
    decq %rax              # rax = n - 1
    # Number of iterations = n - 2
    decq %rax              # rax = n - 2
    cmpq $0, %rax
    jle .Louter_done1

    lea 8(%r15), %rcx      # rcx = B + 8 = &B[1]
    lea 16(%r14), %rax     # rax = A + 16 = &A[2]
    # A[0] is at r14, A[1] is at rbx, A[2] is at rax
    # For i=1: A[i-1]=A[0], A[i]=A[1], A[i+1]=A[2]

    # We'll use a scalar loop for simplicity and correctness
    movq %r13, %r11        # r11 = n
    decq %r11              # r11 = n - 1
    # Loop: for i = 1 to n-2
    # Actually let me restructure: loop i from 1 to n-2
    # Let me use a different approach with a counter

    # Reset
    lea 8(%r15), %rcx      # &B[1]
    movq $1, %rax          # i = 1

.Lloop1:
    # A[i-1] is at r14 + (i-1)*8, A[i] at r14 + i*8, A[i+1] at r14 + (i+1)*8
    # We can compute addresses from rbx = A+8 = &A[1]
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

    addq $8, %rbx          # advance to next i (A pointer moves by 8)
    addq $8, %rcx          # advance B pointer by 8
    incq %rax
    cmpq %r11, %rax
    jl .Lloop1

.Louter_done1:
    # Second half: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movq %r13, %r11        # r11 = n
    decq %r11              # r11 = n - 1

    lea 8(%r15), %rcx      # &B[1]
    lea 8(%r14), %rbx      # &A[1]
    movq $1, %rax          # i = 1

.Lloop2:
    # B[i-1] = rcx - 8, B[i] = rcx, B[i+1] = rcx + 8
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
    cmpq %r11, %rax
    jl .Lloop2

    decq %r12
    jg .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 8
    .LC0:
    .double 1.0 / 3.0

    .size jacobi1d, .-jacobi1d
