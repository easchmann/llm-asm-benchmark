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

    # Compute row byte stride = n * 8
    movq    %r14, %rax
    shlq    $3, %rax          # n * 8 bytes per row
    movq    %rax, %rbp        # stride

    # Main tsteps loop
.Ltstep_loop:
    # Step 1: Compute B from A
    movq    $1, %rcx          # i = 1

.Lrow1_loop:
    # Compute row offset = i * n * 8
    movq    %rcx, %rax
    imulq   %r14, %rax        # i * n
    shlq    $3, %rax          # i * n * 8
    
    # Pointer setup
    leaq    (%r13,%rax), %r8  # A + i*n*8 (current element)
    leaq    -8(%r8), %r9      # A[i][j-1]
    leaq    8(%r8), %r10      # A[i][j+1]
    leaq    (%r13,%rax), %r11 # A + i*n*8
    subq    %rbp, %r11        # A + (i-1)*n*8 (up)
    leaq    (%r13,%rax), %rsi
    addq    %rbp, %rsi        # A + (i+1)*n*8 (down)
    
    # B pointer for row i
    leaq    (%r12,%rax), %rdi

    # Column loop: j = 1 to n-2
    movq    $1, %rbx          # j = 1

.Lcol1_loop:
    # Load 5 values from A
    movsd   (%r9), %xmm0      # A[i][j-1]
    addsd   (%r8), %xmm0      # + A[i][j]
    addsd   (%r10), %xmm0     # + A[i][j+1]
    addsd   (%r11), %xmm0     # + A[i-1][j]
    addsd   (%rsi), %xmm0     # + A[i+1][j]
    mulsd   .Lc05(%rip), %xmm0
    movsd   %xmm0, (%rdi)     # B[i][j]

    # Advance pointers by 8 bytes
    addq    $8, %r9
    addq    $8, %r8
    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %rsi
    addq    $8, %rdi

    incq    %rbx
    cmpq    %r14, %rbx
    jl      .Lcol1_loop

    incq    %rcx
    cmpq    %r14, %rcx
    jl      .Lrow1_loop

    # Step 2: Compute A from B
    movq    $1, %rcx          # i = 1

.Lrow2_loop:
    # Compute row offset = i * n * 8
    movq    %rcx, %rax
    imulq   %r14, %rax        # i * n
    shlq    $3, %rax          # i * n * 8
    
    # Pointer setup
    leaq    (%r12,%rax), %r8  # B + i*n*8 (current element)
    leaq    -8(%r8), %r9      # B[i][j-1]
    leaq    8(%r8), %r10      # B[i][j+1]
    leaq    (%r12,%rax), %r11
    subq    %rbp, %r11        # B + (i-1)*n*8 (up)
    leaq    (%r12,%rax), %rsi
    addq    %rbp, %rsi        # B + (i+1)*n*8 (down)
    
    # A pointer for row i
    leaq    (%r13,%rax), %rdi

    # Column loop: j = 1 to n-2
    movq    $1, %rbx          # j = 1

.Lcol2_loop:
    # Load 5 values from B
    movsd   (%r9), %xmm0      # B[i][j-1]
    addsd   (%r8), %xmm0      # + B[i][j]
    addsd   (%r10), %xmm0     # + B[i][j+1]
    addsd   (%r11), %xmm0     # + B[i-1][j]
    addsd   (%rsi), %xmm0     # + B[i+1][j]
    mulsd   .Lc05(%rip), %xmm0
    movsd   %xmm0, (%rdi)     # A[i][j]

    # Advance pointers
    addq    $8, %r9
    addq    $8, %r8
    addq    $8, %r10
    addq    $8, %r11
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

    .section .note.GNU-stack,"",@progbits
