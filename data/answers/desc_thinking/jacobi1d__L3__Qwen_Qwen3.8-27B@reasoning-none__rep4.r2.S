    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V x86-64 calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10

    # Save arguments in callee-saved registers
    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # If tsteps <= 0, just return
    cmpq    $0, %r12
    jle     .Ldone

    # Compute n-2 (number of interior elements)
    movq    %r13, %rbx
    subq    $2, %rbx        # rbx = n - 2

    # If no interior elements, return
    cmpq    $0, %rbx
    jle     .Ldone

    # Load constant 0.25 into xmm1
    movsd   .Lconst_025(%rip), %xmm1

.Louter_loop:
    # ---- Pass 1: update B from A ----
    # For i from 1 to n-2:
    #   B[i] = (A[i-1] + 2*A[i] + A[i+1]) / 4

    leaq    0(%r14), %rax        # rax = &A[0]  (points to A[i-1] when i=1)
    leaq    8(%r14), %r10        # r10 = &A[1]  (points to A[i])
    leaq    16(%r14), %rdx       # rdx = &A[2]  (points to A[i+1])
    leaq    8(%r15), %rcx        # rcx = &B[1]  (points to B[i])

    movq    %rbx, %r8            # r8 = n-2 (loop counter)

.Lpass1:
    movsd   (%rax), %xmm0       # xmm0 = A[i-1]
    movsd   (%r10), %xmm2       # xmm2 = A[i]
    movsd   (%rdx), %xmm3       # xmm3 = A[i+1]

    # Compute: 0.25 * (A[i-1] + 2*A[i] + A[i+1])
    addsd   %xmm2, %xmm0        # xmm0 = A[i-1] + A[i]
    addsd   %xmm2, %xmm0        # xmm0 = A[i-1] + 2*A[i]
    addsd   %xmm3, %xmm0        # xmm0 = A[i-1] + 2*A[i] + A[i+1]
    mulsd   %xmm1, %xmm0        # xmm0 = 0.25 * (sum)

    movsd   %xmm0, (%rcx)       # B[i] = result

    addq    $8, %rax
    addq    $8, %r10
    addq    $8, %rdx
    addq    $8, %rcx

    decq    %r8
    jnz     .Lpass1

    # ---- Pass 2: update A from B ----
    # For i from 1 to n-2:
    #   A[i] = (B[i-1] + 2*B[i] + B[i+1]) / 4

    leaq    0(%r15), %rax        # rax = &B[0]
    leaq    8(%r15), %r10        # r10 = &B[1]
    leaq    16(%r15), %rdx       # rdx = &B[2]
    leaq    8(%r14), %rcx        # rcx = &A[1]

    movq    %rbx, %r8            # r8 = n-2 (loop counter)

.Lpass2:
    movsd   (%rax), %xmm0       # xmm0 = B[i-1]
    movsd   (%r10), %xmm2       # xmm2 = B[i]
    movsd   (%rdx), %xmm3       # xmm3 = B[i+1]

    # Compute: 0.25 * (B[i-1] + 2*B[i] + B[i+1])
    addsd   %xmm2, %xmm0        # xmm0 = B[i-1] + B[i]
    addsd   %xmm2, %xmm0        # xmm0 = B[i-1] + 2*B[i]
    addsd   %xmm3, %xmm0        # xmm0 = B[i-1] + 2*B[i] + B[i+1]
    mulsd   %xmm1, %xmm0        # xmm0 = 0.25 * (sum)

    movsd   %xmm0, (%rcx)       # A[i] = result

    addq    $8, %rax
    addq    $8, %r10
    addq    $8, %rdx
    addq    $8, %rcx

    decq    %r8
    jnz     .Lpass2

    # End of one Jacobi iteration
    decq    %r12
    jnz     .Louter_loop

.Ldone:
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d

    .data
    .align 8
.Lconst_025:
    .double 0.25
