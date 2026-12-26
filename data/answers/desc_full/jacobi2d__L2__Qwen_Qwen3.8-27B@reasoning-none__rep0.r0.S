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
    # tsteps = rdi
    # n      = rsi
    # A      = rdx
    # B      = rcx

    # We'll use:
    # r12 = n
    # r13 = tsteps
    # r14 = A
    # r15 = B
    # rbx = n*n (total elements) -- maybe not needed
    # %rsi for loop variable i, %rdx for loop variable j? Let's use registers carefully.

    movq    %rsi, %r12      # r12 = n
    movq    %rdi, %r13      # r13 = tsteps
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # If tsteps <= 0, just return (but problem says tsteps >= 1)
    cmpq    $0, %r13
    jle     .Ldone

    # Precompute n-2 for the inner loop bounds
    # Interior indices: i from 1 to n-2 (inclusive), j from 1 to n-2 (inclusive)
    # So number of interior points per row = n - 2

    # We'll use a double loop: outer over tsteps, then two sub-loops over i,j
    # For each step:
    #   For i = 1 to n-2:
    #     For j = 1 to n-2:
    #       B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i+1,j] + A[i-1,j])
    #   For i = 1 to n-2:
    #     For j = 1 to n-2:
    #       A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i+1,j] + B[i-1,j])

    # Let's use:
    # %r8 = i (row index)
    # %r9 = j (col index)
    # %r10 = n-2 (max interior index, inclusive)
    # %r11 = n (for stride)

    # Actually, let's set up:
    # %r10 = n - 2  (so loop from 1 to n-2 inclusive, count = n-2)
    movq    %r12, %r10
    subq    $2, %r10         # r10 = n - 2

    # n is at least 3, so n-2 >= 1

.Louter_tsteps:
    # Sub-loop 1: compute B from A
    movq    $1, %r8          # i = 1
.Linner1_i:
    # For each i, compute j from 1 to n-2
    # A[i,j] is at A + i*n + j
    # We'll compute pointer to A[i,1] = A + i*n + 1
    # And A[i,1-1] = A[i,0], A[i,1+1] = A[i,2], A[i-1,1], A[i+1,1]

    movq    $1, %r9          # j = 1
    # Precompute row pointers for this i
    # base_A_i = A + i*n
    # We'll use %rax for base_A_i
    movq    %r12, %rax
    imulq   %r8, %rax        # rax = i * n
    leaq    (%r14, %rax, 1), %rax   # rax = &A[i][0]

    # Now for j from 1 to n-2:
    # A[i][j]     = *(rax + j*8)
    # A[i][j-1]   = *(rax + (j-1)*8)
    # A[i][j+1]   = *(rax + (j+1)*8)
    # A[i-1][j]   = *(rax - n*8 + j*8)
    # A[i+1][j]   = *(rax + n*8 + j*8)

    # B[i][j] = *(r15 + i*n + j)*8

    # Let's use a loop with j
.Linner1_j:
    # Compute addresses
    # offset_j = j * 8
    movq    %r9, %rax
    shlq    $3, %rax         # rax = j * 8

    # A[i][j]
    leaq    (%r14, %r8, 1), %rcx   # temp
    movq    %r12, %rax
    imulq   %r8, %rax              # rax = i*n
    leaq    (%r14, %rax, 1), %rax  # rax = &A[i][0]
    movsd   8*(%rax, %r9, 8), %xmm0   # A[i][j] -- wait, let me be more careful

    # Let me redo this more carefully
    # &A[i][j] = A + (i*n + j) * 8
    # &A[i][j-1] = A + (i*n + j - 1) * 8
    # &A[i][j+1] = A + (i*n + j + 1) * 8
    # &A[i-1][j] = A + ((i-1)*n + j) * 8
    # &A[i+1][j] = A + ((i+1)*n + j) * 8

    # Compute i*n
    movq    %r12, %rax
    imulq   %r8, %rax        # rax = i*n

    # A[i][j]
    leaq    (%rax, %r9), %rcx   # rcx = i*n + j
    shlq    $3, %rcx
    leaq    (%r14, %rcx, 1), %rcx
    movsd   (%rcx), %xmm0       # A[i][j]

    # A[i][j-1]
    leaq    (%rax, %r9), %rcx
    subq    $1, %rcx
    shlq    $3, %rcx
    leaq    (%r14, %rcx, 1), %rcx
    movsd   (%rcx), %xmm1       # A[i][j-1]

    # A[i][j+1]
    leaq    (%rax, %r9), %rcx
    addq    $1, %rcx
    shlq    $3, %rcx
    leaq    (%r14, %rcx, 1), %rcx
    movsd   (%rcx), %xmm2       # A[i][j+1]

    # A[i-1][j]
    movq    %r12, %rax
    leaq    (%r8, $-1), %rcx     # rcx = i-1
    imulq   %rax, %rcx           # rcx = (i-1)*n
    addq    %r9, %rcx            # rcx = (i-1)*n + j
    shlq    $3, %rcx
    leaq    (%r14, %rcx, 1), %rcx
    movsd   (%rcx), %xmm3       # A[i-1][j]

    # A[i+1][j]
    movq    %r12, %rax
    leaq    (%r8, $1), %rcx     # rcx = i+1
    imulq   %rax, %rcx           # rcx = (i+1)*n
    addq    %r9, %rcx            # rcx = (i+1)*n + j
    shlq    $3, %rcx
    leaq    (%r14, %rcx, 1), %rcx
    movsd   (%rcx), %xmm4       # A[i+1][j]

    # Sum: A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    # 0.2 in double: 0.2 = 1/5. The exact double representation is 0x3FCCCCCCCCCCCCCC
    # We can load it from a constant or use a multiplication.
    # Let's define a constant.

    # Actually, let's use a movsd from a local constant.

    # For now, let's use a movabs to load the constant.
    # 0.2 as double: sign=0, exp=0x3F5, frac=0x5555555555556 (approximately)
    # Better to just define it.

    # Let me use a different approach: multiply by 0.2 using a constant.
    # I'll put the constant in a section or just use movsd from a label.

    # For simplicity in this implementation, let me use a hardcoded load.
    # The double 0.2 is: 0x3FCCCCCCCCCCCCCC

    # Let me store it:
    movabs  $0x3FCCCCCCCCCCCCCC, %rax
    movsd   %rax, %xmm1
    mulsd   %xmm1, %xmm0

    # Store to B[i][j]
    movq    %r12, %rax
    imulq   %r8, %rax        # rax = i*n
    addq    %r9, %rax        # rax = i*n + j
    shlq    $3, %rax
    leaq    (%r15, %rax, 1), %rax
    movsd   %xmm0, (%rax)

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
.Linner2_j:
    # Compute addresses for B
    # &B[i][j] = B + (i*n + j) * 8
    # &B[i][j-1], &B[i][j+1], &B[i-1][j], &B[i+1][j]

    # Compute i*n
    movq    %r12, %rax
    imulq   %r8, %rax        # rax = i*n

    # B[i][j]
    leaq    (%rax, %r9), %rcx
    shlq    $3, %rcx
    leaq    (%r15, %rcx, 1), %rcx
    movsd   (%rcx), %xmm0       # B[i][j]

    # B[i][j-1]
    leaq    (%rax, %r9), %rcx
    subq    $1, %rcx
    shlq    $3, %rcx
    leaq    (%r15, %rcx, 1), %rcx
    movsd   (%rcx), %xmm1       # B[i][j-1]

    # B[i][j+1]
    leaq    (%rax, %r9), %rcx
    addq    $1, %rcx
    shlq    $3, %rcx
    leaq    (%r15, %rcx, 1), %rcx
    movsd   (%rcx), %xmm2       # B[i][j+1]

    # B[i-1][j]
    movq    %r12, %rax
    leaq    (%r8, $-1), %rcx
    imulq   %rax, %rcx
    addq    %r9, %rcx
    shlq    $3, %rcx
    leaq    (%r15, %rcx, 1), %rcx
    movsd   (%rcx), %xmm3       # B[i-1][j]

    # B[i+1][j]
    movq    %r12, %rax
    leaq    (%r8, $1), %rcx
    imulq   %rax, %rcx
    addq    %r9, %rcx
    shlq    $3, %rcx
    leaq    (%r15, %rcx, 1), %rcx
    movsd   (%rcx), %xmm4       # B[i+1][j]

    # Sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    movabs  $0x3FCCCCCCCCCCCCCC, %rax
    movsd   %rax, %xmm1
    mulsd   %xmm1, %xmm0

    # Store to A[i][j]
    movq    %r12, %rax
    imulq   %r8, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    leaq    (%r14, %rax, 1), %rax
    movsd   %xmm0, (%rax)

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

    .section .rodata
    .align 8
.Ldouble02:
    .quad 0x3FCCCCCCCCCCCCCC
    .previous
