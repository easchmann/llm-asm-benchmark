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
    movq    %r12, %r10
    subq    $2, %r10         # r10 = n - 2

    # 0.2 as double: 0x3FCCCCCCCCCCCCCC
    # Preload into xmm6 once
    movabs  $0x3FCCCCCCCCCCCCCC, %rax
    movsd   %rax, %xmm6

.Louter_tsteps:
    # Sub-loop 1: compute B from A
    movq    $1, %r8          # i = 1
.Linner1_i:
    movq    $1, %r9          # j = 1

    # Precompute base pointers for row i in A
    # &A[i][0] = A + i*n*8
    movq    %r12, %rax
    imulq   %r8, %rax        # rax = i*n
    shlq    $3, %rax         # rax = i*n*8
    leaq    (%r14, %rax, 1), %rax   # rax = &A[i][0]

    # &A[i-1][0] = &A[i][0] - n*8
    movq    %r12, %rcx
    shlq    $3, %rcx         # rcx = n*8
    subq    %rcx, %rax       # rax = &A[i-1][0]... wait, no
    # Let me redo: rax = &A[i][0]
    # We need separate pointers

    # Let's use registers more carefully:
    # %rax = &A[i][0]
    # We'll compute addresses relative to rax and r14

    # Actually, let me use a simpler approach with offsets
    # For j-th element in row i:
    # &A[i][j]   = A + (i*n + j)*8
    # &A[i][j-1] = A + (i*n + j - 1)*8
    # &A[i][j+1] = A + (i*n + j + 1)*8
    # &A[i-1][j] = A + ((i-1)*n + j)*8
    # &A[i+1][j] = A + ((i+1)*n + j)*8

    # Precompute i*n
    movq    %r12, %rax
    imulq   %r8, %rax        # rax = i*n

    # Precompute (i-1)*n and (i+1)*n
    leaq    (%rax, $-1), %rcx  # rcx = i*n - 1... no, we need (i-1)*n
    # (i-1)*n = i*n - n
    subq    %r12, %rcx       # rcx = (i-1)*n  [but rax was overwritten? No, rax is i*n, rcx = i*n-1, then sub n = i*n-1-n... wrong]

    # Let me be more careful:
    movq    %r12, %rax
    imulq   %r8, %rax        # rax = i*n

    # (i-1)*n = i*n - n
    movq    %rax, %rcx
    subq    %r12, %rcx       # rcx = (i-1)*n

    # (i+1)*n = i*n + n
    movq    %rax, %rdx
    addq    %r12, %rdx       # rdx = (i+1)*n

.Linner1_j:
    # j is in r9

    # &A[i][j] = A + (i*n + j)*8
    leaq    (%rax, %r9), %r11    # r11 = i*n + j
    shlq    $3, %r11             # r11 = (i*n + j)*8
    leaq    (%r14, %r11, 1), %r11  # r11 = &A[i][j]
    movsd   (%r11), %xmm0

    # &A[i][j-1] = A + (i*n + j - 1)*8
    leaq    (%rax, %r9), %r11
    subq    $1, %r11
    shlq    $3, %r11
    leaq    (%r14, %r11, 1), %r11
    movsd   (%r11), %xmm1

    # &A[i][j+1] = A + (i*n + j + 1)*8
    leaq    (%rax, %r9), %r11
    addq    $1, %r11
    shlq    $3, %r11
    leaq    (%r14, %r11, 1), %r11
    movsd   (%r11), %xmm2

    # &A[i-1][j] = A + ((i-1)*n + j)*8
    leaq    (%rcx, %r9), %r11
    shlq    $3, %r11
    leaq    (%r14, %r11, 1), %r11
    movsd   (%r11), %xmm3

    # &A[i+1][j] = A + ((i+1)*n + j)*8
    leaq    (%rdx, %r9), %r11
    shlq    $3, %r11
    leaq    (%r14, %r11, 1), %r11
    movsd   (%r11), %xmm4

    # Sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    mulsd   %xmm6, %xmm0

    # Store to B[i][j] = B + (i*n + j)*8
    leaq    (%rax, %r9), %r11
    shlq    $3, %r11
    leaq    (%r15, %r11, 1), %r11
    movsd   %xmm0, (%r11)

    # Increment j
    addq    $1, %r9
    cmpq    %r10, %r9
    jle     .Linner1_j

    # Increment i
    addq    $1, %r8
    cmpq    %r10, %r8
    jle     .Linner1_i

    # Sub-loop 2: compute A from B
    movq    $1, %r8          # i = 1
.Linner2_i:
    movq    $1, %r9          # j = 1

    # Precompute i*n
    movq    %r12, %rax
    imulq   %r8, %rax        # rax = i*n

    # (i-1)*n
    movq    %rax, %rcx
    subq    %r12, %rcx       # rcx = (i-1)*n

    # (i+1)*n
    movq    %rax, %rdx
    addq    %r12, %rdx       # rdx = (i+1)*n

.Linner2_j:
    # &B[i][j] = B + (i*n + j)*8
    leaq    (%rax, %r9), %r11
    shlq    $3, %r11
    leaq    (%r15, %r11, 1), %r11
    movsd   (%r11), %xmm0

    # &B[i][j-1]
    leaq    (%rax, %r9), %r11
    subq    $1, %r11
    shlq    $3, %r11
    leaq    (%r15, %r11, 1), %r11
    movsd   (%r11), %xmm1

    # &B[i][j+1]
    leaq    (%rax, %r9), %r11
    addq    $1, %r11
    shlq    $3, %r11
    leaq    (%r15, %r11, 1), %r11
    movsd   (%r11), %xmm2

    # &B[i-1][j]
    leaq    (%rcx, %r9), %r11
    shlq    $3, %r11
    leaq    (%r15, %r11, 1), %r11
    movsd   (%r11), %xmm3

    # &B[i+1][j]
    leaq    (%rdx, %r9), %r11
    shlq    $3, %r11
    leaq    (%r15, %r11, 1), %r11
    movsd   (%r11), %xmm4

    # Sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    mulsd   %xmm6, %xmm0

    # Store to A[i][j] = A + (i*n + j)*8
    leaq    (%rax, %r9), %r11
    shlq    $3, %r11
    leaq    (%r14, %r11, 1), %r11
    movsd   %xmm0, (%r11)

    # Increment j
    addq    $1, %r9
    cmpq    %r10, %r9
    jle     .Linner2_j

    # Increment i
    addq    $1, %r8
    cmpq    %r10, %r8
    jle     .Linner2_i

    # Decrement tsteps
    decq    %r13
    cmpq    $0, %r13
    jg      .Louter_tsteps

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .previous
