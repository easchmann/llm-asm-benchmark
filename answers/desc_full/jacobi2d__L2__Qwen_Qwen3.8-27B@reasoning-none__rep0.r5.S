    .text
    .globl jacobi2d
    .p2align 4

# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V x86-64:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rsi, %r12      # r12 = n
    movq    %rdi, %r13      # r13 = tsteps
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # If tsteps <= 0, just return
    cmpq    $0, %r13
    jle     .Ldone

    # Precompute n-2 for the inner loop bounds
    # Interior indices: i from 1 to n-2 (inclusive), j from 1 to n-2 (inclusive)
    movq    %r12, %rax
    subq    $2, %rax         # rax = n - 2 (upper bound, inclusive)

    # Store 0.2 as a double on the stack
    # 0.2 in double = 0x3FCCCCCCCCCCCCCC
    subq    $16, %rsp
    movabs  $0x3FCCCCCCCCCCCCCC, %rax
    movq    %rax, (%rsp)

.Louter_tsteps:
    # Load 0.2 into xmm7 (will keep it in xmm7 for the entire tstep iteration)
    movsd   (%rsp), %xmm7

    # Sub-loop 1: compute B from A
    movq    $1, %r8          # i = 1
.Linner1_i:
    movq    $1, %r9          # j = 1

    # Precompute i*n, (i-1)*n, (i+1)*n
    movq    %r12, %rax
    imulq   %r8, %rax        # rax = i*n

    movq    %rax, %rcx
    subq    %r12, %rcx       # rcx = (i-1)*n

    movq    %rax, %rdx
    addq    %r12, %rdx       # rdx = (i+1)*n

.Linner1_j:
    # j is in r9
    # Compute base index i*n
    movq    %rax, %r11
    # r11 = i*n (element count), we'll add j and multiply by 8

    # &A[i][j] = A + (i*n + j)*8
    leaq    (%r14, %r11, 8), %r11
    addq    %r9, %r11
    movsd   (%r11), %xmm0

    # &A[i][j-1] = A + (i*n + j - 1)*8
    movsd   -8(%r11), %xmm1

    # &A[i][j+1] = A + (i*n + j + 1)*8
    movsd   8(%r11), %xmm2

    # &A[i-1][j] = A + ((i-1)*n + j)*8
    leaq    (%r14, %rcx, 8), %r11
    addq    %r9, %r11
    movsd   (%r11), %xmm3

    # &A[i+1][j] = A + ((i+1)*n + j)*8
    leaq    (%r14, %rdx, 8), %r11
    addq    %r9, %r11
    movsd   (%r11), %xmm4

    # Sum: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    mulsd   %xmm7, %xmm0

    # Store to B[i][j] = B + (i*n + j)*8
    leaq    (%r15, %rax, 8), %r11
    addq    %r9, %r11
    movsd   %xmm0, (%r11)

    # Increment j
    addq    $1, %r9
    cmpq    %rax, %r9
    jle     .Linner1_j

    # Increment i
    addq    $1, %r8
    cmpq    %rax, %r8
    jle     .Linner1_i

    # Sub-loop 2: compute A from B
    movq    $1, %r8          # i = 1
.Linner2_i:
    movq    $1, %r9          # j = 1

    # Precompute i*n, (i-1)*n, (i+1)*n
    movq    %r12, %rax
    imulq   %r8, %rax        # rax = i*n

    movq    %rax, %rcx
    subq    %r12, %rcx       # rcx = (i-1)*n

    movq    %rax, %rdx
    addq    %r12, %rdx       # rdx = (i+1)*n

.Linner2_j:
    # j is in r9
    # Compute base index i*n
    movq    %rax, %r11

    # &B[i][j] = B + (i*n + j)*8
    leaq    (%r15, %r11, 8), %r11
    addq    %r9, %r11
    movsd   (%r11), %xmm0

    # &B[i][j-1] = B + (i*n + j - 1)*8
    movsd   -8(%r11), %xmm1

    # &B[i][j+1] = B + (i*n + j + 1)*8
    movsd   8(%r11), %xmm2

    # &B[i-1][j] = B + ((i-1)*n + j)*8
    leaq    (%r15, %rcx, 8), %r11
    addq    %r9, %r11
    movsd   (%r11), %xmm3

    # &B[i+1][j] = B + ((i+1)*n + j)*8
    leaq    (%r15, %rdx, 8), %r11
    addq    %r9, %r11
    movsd   (%r11), %xmm4

    # Sum: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    mulsd   %xmm7, %xmm0

    # Store to A[i][j] = A + (i*n + j)*8
    leaq    (%r14, %rax, 8), %r11
    addq    %r9, %r11
    movsd   %xmm0, (%r11)

    # Increment j
    addq    $1, %r9
    cmpq    %rax, %r9
    jle     .Linner2_j

    # Increment i
    addq    $1, %r8
    cmpq    %rax, %r8
    jle     .Linner2_i

    # Decrement tsteps
    decq    %r13
    cmpq    $0, %r13
    jg      .Louter_tsteps

.Ldone:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
