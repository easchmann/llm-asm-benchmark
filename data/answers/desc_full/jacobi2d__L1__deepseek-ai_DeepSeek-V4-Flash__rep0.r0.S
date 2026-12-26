    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $8, %rsp          # align stack to 16 bytes

    movq    %rdi, %r15        # tsteps
    movq    %rsi, %r14        # n
    movq    %rdx, %r13        # A
    movq    %rcx, %r12        # B

    # We'll use rbp as row counter for outer loops
    # rbx as column counter

    # Compute n-2 (inner size)
    leaq    -2(%r14), %rbp    # inner rows = n-2
    leaq    -2(%r14), %rbx    # inner cols = n-2 (will use later)

    # Check if we can use 4-wide (AVX) or 2-wide (SSE2) for column loop
    # We'll handle general case with scalar fallback if n is small.

    # Outer loop over tsteps
    movq    %r15, %rax
    testq   %rax, %rax
    je      .Lend

.Ltstep_loop:
    # Step 1: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    # Loop over rows i = 1 .. n-2
    movq    $1, %rcx          # i = 1 (use rcx as row index)
    leaq    (%r13), %rdx      # A ptr for row i
    leaq    (%r13), %rsi      # A ptr for row i-1
    addq    %r14, %rsi        # advance to row 1 (since start at row 0)
    # We'll adjust after each row

.Lrow1_loop:
    # For row i (rcx), compute B row i from A rows i-1, i, i+1
    # Compute pointers: A_i = A + i*n
    # We'll maintain: r8 = A + i*n, r9 = A + (i-1)*n, r10 = A + (i+1)*n
    movq    %r14, %rax
    imulq   %rcx, %rax        # i*n
    leaq    (%r13,%rax,8), %r8   # A + i*n
    leaq    -8(%r8), %r9      # A + i*n - 1 (j-1)
    leaq    8(%r8), %r10      # A + i*n + 1 (j+1)
    leaq    -8(%r8), %r11     # A + (i-1)*n (we'll fix)
    # For A[i-1][j] pointer = A + (i-1)*n + j -> we'll compute later with loop

    # B row pointer = B + i*n
    leaq    (%r12,%rax,8), %rdi

    # Column loop: j = 1 .. n-2
    movq    $1, %rsi          # j = 1
    # Compute A+ (i-1)*n + 1
    movq    %r14, %rax
    decq    %rax
    imulq   %rcx, %rax        # (i-1)*n
    leaq    (%r13,%rax,8), %rsi_ptr
    addq    $8, %rsi_ptr      # +1

.Lcol1_loop:
    # Load 5 values: A[i][j-1], A[i][j], A[i][j+1], A[i-1][j], A[i+1][j]
    movsd   (%r9), %xmm0      # A[i][j-1]
    addsd   (%r8), %xmm0      # + A[i][j]
    addsd   (%r10), %xmm0     # + A[i][j+1]
    addsd   (%rsi_ptr), %xmm0 # + A[i-1][j]
    movq    %r8, %rax
    addq    %r14, %rax        # A + (i+1)*n
    shlq    $3, %rax
    addq    %r13, %rax
    addsd   (%rax), %xmm0     # + A[i+1][j]
    mulsd   .Lc05(%rip), %xmm0
    movsd   %xmm0, (%rdi)     # B[i][j]

    # Advance pointers for next j
    addq    $8, %r9
    addq    $8, %r8
    addq    $8, %r10
    addq    $8, %rdi
    incq    %rsi_ptr

    incq    %rsi
    cmpq    %r14, %rsi        # j < n-1 ?
    jl      .Lcol1_loop

    # Next row
    incq    %rcx
    cmpq    %r14, %rcx        # i < n-1 ?
    jl      .Lrow1_loop

    # Step 2: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    # Similar loop but with A and B swapped roles
    movq    $1, %rcx          # i = 1
.Lrow2_loop:
    # Compute B row pointers
    movq    %r14, %rax
    imulq   %rcx, %rax        # i*n
    leaq    (%r12,%rax,8), %r8   # B + i*n
    leaq    -8(%r8), %r9      # B + i*n -1
    leaq    8(%r8), %r10      # B + i*n +1

    # A row pointer
    leaq    (%r13,%rax,8), %rdi

    # j = 1
    movq    $1, %rsi
    # B[i-1][j] pointer
    movq    %r14, %rax
    decq    %rax
    imulq   %rcx, %rax
    leaq    (%r12,%rax,8), %rsi_ptr
    addq    $8, %rsi_ptr

.Lcol2_loop:
    movsd   (%r9), %xmm0      # B[i][j-1]
    addsd   (%r8), %xmm0      # + B[i][j]
    addsd   (%r10), %xmm0     # + B[i][j+1]
    addsd   (%rsi_ptr), %xmm0 # + B[i-1][j]
    movq    %r8, %rax
    addq    %r14, %rax        # B + (i+1)*n
    shlq    $3, %rax
    addq    %r12, %rax
    addsd   (%rax), %xmm0     # + B[i+1][j]
    mulsd   .Lc05(%rip), %xmm0
    movsd   %xmm0, (%rdi)     # A[i][j]

    addq    $8, %r9
    addq    $8, %r8
    addq    $8, %r10
    addq    $8, %rdi
    incq    %rsi_ptr

    incq    %rsi
    cmpq    %r14, %rsi
    jl      .Lcol2_loop

    incq    %rcx
    cmpq    %r14, %rcx
    jl      .Lrow2_loop

    # Decrement tsteps, loop
    decq    %r15
    jnz     .Ltstep_loop

.Lend:
    addq    $8, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.Lc05:
    .double 0.2
    .size jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
