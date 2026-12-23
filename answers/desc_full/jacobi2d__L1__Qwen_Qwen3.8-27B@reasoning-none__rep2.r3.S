    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 8
    .Lc0256:
        .double 0.2

    .text

jacobi2d:
    # void jacobi2d(long tsteps, long n, double *A, double *B)
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r11       # tsteps
    mov    %rsi, %r10       # n
    mov    %rdx, %r12       # A
    mov    %rcx, %r13       # B

    mov    %r10, %r14
    sub    $2, %r14         # r14 = n - 2 (interior count)

    cmp    $0, %r14
    jle    .Ldone

    # Precompute n*8
    mov    %r10, %rbx
    shl    $3, %rbx         # rbx = n*8

    # Load 0.2
    movsd  .Lc0256(%rip), %xmm5

    xor    %r8, %r8         # timestep counter

.Ltloop:
    # --- Pass 1: A -> B ---
    mov    $1, %r9          # i = 1
.Li1:
    # Compute row pointers for A and B
    # row_i_A = A + i*n*8
    mov    %r9, %rax
    imul   %r10, %rax
    shl    $3, %rax         # rax = i*n*8

    # A row i-1
    mov    %rax, %r15
    sub    %rbx, %r15
    lea    (%r12,%r15), %rdx   # rdx = A + (i-1)*n*8

    # A row i
    lea    (%r12,%rax), %rcx   # rcx = A + i*n*8

    # A row i+1
    mov    %rax, %r15
    add    %rbx, %r15
    lea    (%r12,%r15), %rsi   # rsi = A + (i+1)*n*8

    # B row i
    lea    (%r13,%rax), %rdi   # rdi = B + i*n*8

    # Inner loop j = 1 to n-2
    mov    $1, %r15
.Lj1:
    # r15 = j
    # offset = j * 8
    mov    %r15, %rax
    shl    $3, %rax         # rax = j*8

    # B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])

    # A[i][j-1]
    lea    (%rcx,%rax), %r15
    movsd  -8(%r15), %xmm0

    # A[i][j]
    lea    8(%rcx,%rax), %r15
    movsd  (%r15), %xmm1

    # A[i][j+1]
    lea    16(%rcx,%rax), %r15
    movsd  (%r15), %xmm2

    # A[i-1][j]
    lea    (%rdx,%rax), %r15
    movsd  (%r15), %xmm3

    # A[i+1][j]
    lea    (%rsi,%rax), %r15
    movsd  (%r15), %xmm4

    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm4, %xmm0
    mulsd  %xmm5, %xmm0

    # Store to B[i][j]
    lea    (%rdi,%rax), %r15
    movsd  %xmm0, (%r15)

    inc    %r15
    cmp    %r14, %r15
    jle    .Lj1

    inc    %r9
    cmp    %r14, %r9
    jle    .Li1

    # --- Pass 2: B -> A ---
    mov    $1, %r9          # i = 1
.Li2:
    # Compute row pointers for B and A
    mov    %r9, %rax
    imul   %r10, %rax
    shl    $3, %rax         # rax = i*n*8

    # B row i-1
    mov    %rax, %r15
    sub    %rbx, %r15
    lea    (%r13,%r15), %rdx   # rdx = B + (i-1)*n*8

    # B row i
    lea    (%r13,%rax), %rcx   # rcx = B + i*n*8

    # B row i+1
    mov    %rax, %r15
    add    %rbx, %r15
    lea    (%r13,%r15), %rsi   # rsi = B + (i+1)*n*8

    # A row i
    lea    (%r12,%rax), %rdi   # rdi = A + i*n*8

    # Inner loop j = 1 to n-2
    mov    $1, %r15
.Lj2:
    # r15 = j
    mov    %r15, %rax
    shl    $3, %rax         # rax = j*8

    # A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])

    # B[i][j-1]
    lea    (%rcx,%rax), %r15
    movsd  -8(%r15), %xmm0

    # B[i][j]
    lea    8(%rcx,%rax), %r15
    movsd  (%r15), %xmm1

    # B[i][j+1]
    lea    16(%rcx,%rax), %r15
    movsd  (%r15), %xmm2

    # B[i-1][j]
    lea    (%rdx,%rax), %r15
    movsd  (%r15), %xmm3

    # B[i+1][j]
    lea    (%rsi,%rax), %r15
    movsd  (%r15), %xmm4

    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm4, %xmm0
    mulsd  %xmm5, %xmm0

    # Store to A[i][j]
    lea    (%rdi,%rax), %r15
    movsd  %xmm0, (%r15)

    inc    %r15
    cmp    %r14, %r15
    jle    .Lj2

    inc    %r9
    cmp    %r14, %r9
    jle    .Li2

    inc    %r8
    cmp    %r11, %r8
    jl     .Ltloop

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size jacobi2d, .-jacobi2d
