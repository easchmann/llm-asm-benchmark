.globl jacobi2d
.text

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Check parameters: n >= 3, tsteps >= 1
    cmpq $3, %rsi
    jl   .Ldone
    cmpq $0, %rdi
    jle  .Ldone

    # r12 = n * 8 (row stride in bytes)
    leaq (,%rsi,8), %r12

    # r13 = n - 1 (loop bound for i and j, since interior goes to n-2 inclusive)
    movq %rsi, %r13
    decq %r13

    # r14 = tstep counter
    movq %rdi, %r14

    # Constant 0.2 in xmm15
    movsd .Lf20(%rip), %xmm15

.Ltstep:
    # First phase: compute B from A
    movq $1, %r8               # i = 1

.Lrow_AB:
    # r9 = i * r12 (row offset)
    movq %r8, %r9
    imulq %r12, %r9

    # r10 = A + i*row_stride
    leaq (%rdx,%r9), %r10
    # r11 = B + i*row_stride
    leaq (%rcx,%r9), %r11

    movq $1, %r15              # j = 1

.Lcol_AB:
    # Load A[i][j-1], A[i][j], A[i][j+1]
    movsd -8(%r10,%r15,8), %xmm0   # A[i][j-1]
    movsd (%r10,%r15,8), %xmm1     # A[i][j]
    movsd 8(%r10,%r15,8), %xmm2    # A[i][j+1]

    # Load A[i-1][j]: address = (A + (i-1)*row_stride) + j*8
    movq %r10, %rax
    subq %r12, %rax
    movsd (%rax,%r15,8), %xmm3     # A[i-1][j]

    # Load A[i+1][j]: address = (A + (i+1)*row_stride) + j*8
    movq %r10, %rax
    addq %r12, %rax
    movsd (%rax,%r15,8), %xmm4     # A[i+1][j]

    # Sum = A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j]
    addsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    mulsd %xmm15, %xmm1

    # Store to B[i][j]
    movsd %xmm1, (%r11,%r15,8)

    incq %r15
    cmpq %r13, %r15
    jl   .Lcol_AB    # while j <= n-2 (j < n-1)

    incq %r8
    cmpq %r13, %r8
    jl   .Lrow_AB    # while i <= n-2 (i < n-1)

    # Second phase: compute A from B
    movq $1, %r8               # i = 1

.Lrow_BA:
    movq %r8, %r9
    imulq %r12, %r9
    leaq (%rcx,%r9), %r10      # B + i*row_stride
    leaq (%rdx,%r9), %r11      # A + i*row_stride

    movq $1, %r15              # j = 1

.Lcol_BA:
    # Load B[i][j-1], B[i][j], B[i][j+1]
    movsd -8(%r10,%r15,8), %xmm0
    movsd (%r10,%r15,8), %xmm1
    movsd 8(%r10,%r15,8), %xmm2

    # Load B[i-1][j]
    movq %r10, %rax
    subq %r12, %rax
    movsd (%rax,%r15,8), %xmm3

    # Load B[i+1][j]
    movq %r10, %rax
    addq %r12, %rax
    movsd (%rax,%r15,8), %xmm4

    # Sum
    addsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    mulsd %xmm15, %xmm1

    movsd %xmm1, (%r11,%r15,8)

    incq %r15
    cmpq %r13, %r15
    jl   .Lcol_BA

    incq %r8
    cmpq %r13, %r8
    jl   .Lrow_BA

    decq %r14
    jnz  .Ltstep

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
.Lf20:
    .double 0.2
