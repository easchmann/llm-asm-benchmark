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
    subq    $8, %rsp

    movq    %rdi, %r15        # tsteps
    movq    %rsi, %r14        # n
    movq    %rdx, %r13        # A
    movq    %rcx, %r12        # B

    # Main loop using scalar operations (works for all sizes)
.Ltstep_loop:
    # Step 1: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    movq    $1, %rcx          # i = 1

.Lrow1_loop:
    # Compute pointers for this row
    movq    %r14, %rax
    imulq   %rcx, %rax        # i*n
    leaq    (%r13,%rax,8), %r8   # A + i*n
    leaq    -8(%r8), %r9      # A + i*n - 1 (j-1)
    leaq    8(%r8), %r10      # A + i*n + 1 (j+1)
    leaq    (%r13,%rax,8), %rdx # A + i*n (reuse)
    subq    %r14, %rdx        # A + (i-1)*n
    leaq    (%r13,%rax,8), %rsi
    addq    %r14, %rsi        # A + (i+1)*n

    # B row pointer = B + i*n
    leaq    (%r12,%rax,8), %rdi

    # Column loop, j = 1 to n-2
    movq    $1, %rbx          # j = 1

.Lcol1_loop:
    # Load 5 values
    movsd   (%r9), %xmm0      # A[i][j-1]
    addsd   (%r8), %xmm0      # + A[i][j]
    addsd   (%r10), %xmm0     # + A[i][j+1]
    addsd   (%rdx), %xmm0     # + A[i-1][j]
    addsd   (%rsi), %xmm0     # + A[i+1][j]
    mulsd   .Lc05(%rip), %xmm0
    movsd   %xmm0, (%rdi)     # B[i][j]

    # Advance pointers
    addq    $8, %r9
    addq    $8, %r8
    addq    $8, %r10
    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi

    incq    %rbx
    cmpq    %r14, %rbx
    jl      .Lcol1_loop

    incq    %rcx
    cmpq    %r14, %rcx
    jl      .Lrow1_loop

    # Step 2: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    movq    $1, %rcx          # i = 1

.Lrow2_loop:
    # Compute pointers
    movq    %r14, %rax
    imulq   %rcx, %rax        # i*n
    leaq    (%r12,%rax,8), %r8   # B + i*n
    leaq    -8(%r8), %r9      # B + i*n - 1
    leaq    8(%r8), %r10      # B + i*n + 1
    leaq    (%r12,%rax,8), %rdx
    subq    %r14, %rdx        # B + (i-1)*n
    leaq    (%r12,%rax,8), %rsi
    addq    %r14, %rsi        # B + (i+1)*n

    # A row pointer
    leaq    (%r13,%rax,8), %rdi

    movq    $1, %rbx          # j = 1

.Lcol2_loop:
    movsd   (%r9), %xmm0      # B[i][j-1]
    addsd   (%r8), %xmm0      # + B[i][j]
    addsd   (%r10), %xmm0     # + B[i][j+1]
    addsd   (%rdx), %xmm0     # + B[i-1][j]
    addsd   (%rsi), %xmm0     # + B[i+1][j]
    mulsd   .Lc05(%rip), %xmm0
    movsd   %xmm0, (%rdi)     # A[i][j]

    addq    $8, %r9
    addq    $8, %r8
    addq    $8, %r10
    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi

    incq    %rbx
    cmpq    %r14, %rbx
    jl      .Lcol2_loop

    incq    %rcx
    cmpq    %r14, %rcx
    jl      .Lrow2_loop

    decq    %r15
    jnz     .Ltstep_loop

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
