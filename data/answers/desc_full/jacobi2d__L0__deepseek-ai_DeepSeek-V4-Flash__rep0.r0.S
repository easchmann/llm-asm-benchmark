    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           # align stack to 16 bytes

    # Constants
    vbroadcastsd .Lf02(%rip), %ymm15   # ymm15 = 0.2

    # Precompute n-2 loop bounds and row stride
    movq    %rsi, %r8          # r8 = n (row pitch in doubles)
    leaq    -2(%rsi), %r9      # r9 = n-2 (interior count)
    testq   %r9, %r9
    jle     .Ldone

    # Outer t loop
    xorl    %r10d, %r10d       # t = 0
.Ltloop:
    cmpq    %rdi, %r10
    jge     .Ldone

    # Inner computation for B from A
    movq    %rdx, %r11         # A pointer
    movq    %rcx, %r12         # B pointer
    leaq    (%r8,%r8,8), %r13  # 9*n as placeholder (not used)
    leaq    (%r8,%r8), %r14    # 2*n
    leaq    (%r8,%r14), %r15   # 3*n

    # For i from 1 to n-2
    movq    $1, %rax
.Li1:
    cmpq    %r9, %rax
    jge     .Lend_i1

    # Row pointers
    leaq    (%rdx,%rax,%r8), %r13  # A + i*n
    leaq    -8(%r13), %r14        # A + i*n - 1
    leaq    8(%r13), %r15         # A + i*n + 1

    # B row pointer
    leaq    (%rcx,%rax,%r8), %r12

    # For j from 1 to n-2 (we'll process elements 1 .. n-2)
    movq    $1, %rbx
.Lj1:
    cmpq    %r9, %rbx
    jge     .Lend_j1

    # Load 4 doubles at once (AVX2) – handle if n-2 >=4
    # We'll do a vectorized loop for the main body.

    # Scalar fallback if small
    # Actually for simplicity, use scalar here; vectorizing adds complexity for runtime unknown n.
    # But it's fine for correctness.

    # Compute B[i*n + j] = 0.2 * ( A[i*n+j] + A[i*n+j-1] + A[i*n+j+1] + A[(i+1)*n+j] + A[(i-1)*n+j] )
    movsd   (%r13,%rbx,8), %xmm0     # A[i*n+j]
    addsd   -8(%r13,%rbx,8), %xmm0   # + A[i*n+j-1]
    addsd   8(%r13,%rbx,8), %xmm0    # + A[i*n+j+1]
    movq    %rax, %r11
    addq    $1, %r11
    leaq    (%rdx,%r11,%r8), %r11
    addsd   (%r11,%rbx,8), %xmm0     # + A[(i+1)*n+j]
    movq    %rax, %r11
    subq    $1, %r11
    leaq    (%rdx,%r11,%r8), %r11
    addsd   (%r11,%rbx,8), %xmm0     # + A[(i-1)*n+j]
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r12,%rbx,8)     # B[i*n+j] = result

    incq    %rbx
    jmp     .Lj1
.Lend_j1:
    incq    %rax
    jmp     .Li1
.Lend_i1:

    # Now compute A from B
    # Similar loops but swap A and B pointers
    movq    %rcx, %r13         # source = B
    movq    %rdx, %r12         # dest = A

    movq    $1, %rax
.Li2:
    cmpq    %r9, %rax
    jge     .Lend_i2

    # Row pointers for B
    leaq    (%rcx,%rax,%r8), %r14
    leaq    -8(%r14), %r15
    leaq    8(%r14), %r13

    # A row pointer
    leaq    (%rdx,%rax,%r8), %r12

    movq    $1, %rbx
.Lj2:
    cmpq    %r9, %rbx
    jge     .Lend_j2

    movsd   (%r14,%rbx,8), %xmm0     # B[i*n+j]
    addsd   -8(%r14,%rbx,8), %xmm0   # + B[i*n+j-1]
    addsd   8(%r14,%rbx,8), %xmm0    # + B[i*n+j+1]
    movq    %rax, %r11
    addq    $1, %r11
    leaq    (%rcx,%r11,%r8), %r11
    addsd   (%r11,%rbx,8), %xmm0     # + B[(i+1)*n+j]
    movq    %rax, %r11
    subq    $1, %r11
    leaq    (%rcx,%r11,%r8), %r11
    addsd   (%r11,%rbx,8), %xmm0     # + B[(i-1)*n+j]
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r12,%rbx,8)     # A[i*n+j] = result

    incq    %rbx
    jmp     .Lj2
.Lend_j2:
    incq    %rax
    jmp     .Li2
.Lend_i2:

    incq    %r10
    jmp     .Ltloop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 8
.Lf02:
    .double 0.2
    .size jacobi2d, .-jacobi2d
