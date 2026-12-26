    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           # align stack to 16 bytes

    # Load 0.2 constant
    vbroadcastsd .Lf02(%rip), %ymm15

    # r8 = n, r9 = n-2 (interior count)
    movq    %rsi, %r8
    leaq    -2(%rsi), %r9
    
    # If n <= 2, nothing to do
    testq   %r9, %r9
    jle     .Ldone

    # Main time loop
    movq    $0, %r10           # t = 0
.Ltloop:
    cmpq    %rdi, %r10
    jge     .Ldone

    # ==== Phase 1: Compute B from A ====
    # For i = 1 to n-2
    movq    $1, %rax           # i = 1
.Li1:
    cmpq    %r9, %rax
    jg      .Lend_i1

    # Compute row pointers for this i
    # r13 = A + (i-1)*n   (north row)
    # r14 = A + i*n        (center row)
    # r15 = A + (i+1)*n   (south row)
    # r12 = B + i*n        (target row)
    
    leaq    -1(%rax), %r11
    imulq   %r8, %r11
    leaq    (%rdx,%r11,8), %r13

    movq    %rax, %r11
    imulq   %r8, %r11
    leaq    (%rdx,%r11,8), %r14

    leaq    1(%rax), %r11
    imulq   %r8, %r11
    leaq    (%rdx,%r11,8), %r15

    movq    %rax, %r11
    imulq   %r8, %r11
    leaq    (%rcx,%r11,8), %r12

    # Handle interior columns: j = 1 to n-2
    # Use SSE2 for alignment-safe processing
    movq    $1, %rbx           # j = 1
.Lj1:
    cmpq    %r9, %rbx
    jg      .Lend_j1

    movsd   (%r14,%rbx,8), %xmm0     # A[i*n+j]
    addsd   -8(%r14,%rbx,8), %xmm0   # + A[i*n+j-1]
    addsd   8(%r14,%rbx,8), %xmm0    # + A[i*n+j+1]
    addsd   (%r15,%rbx,8), %xmm0     # + A[(i+1)*n+j]
    addsd   (%r13,%rbx,8), %xmm0     # + A[(i-1)*n+j]
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r12,%rbx,8)     # B[i*n+j] = result

    incq    %rbx
    jmp     .Lj1
.Lend_j1:
    incq    %rax
    jmp     .Li1
.Lend_i1:

    # ==== Phase 2: Compute A from B ====
    # For i = 1 to n-2
    movq    $1, %rax           # i = 1
.Li2:
    cmpq    %r9, %rax
    jg      .Lend_i2

    # Compute row pointers for this i
    # r13 = B + (i-1)*n   (north row)
    # r14 = B + i*n        (center row)
    # r15 = B + (i+1)*n   (south row)
    # r12 = A + i*n        (target row)
    
    leaq    -1(%rax), %r11
    imulq   %r8, %r11
    leaq    (%rcx,%r11,8), %r13

    movq    %rax, %r11
    imulq   %r8, %r11
    leaq    (%rcx,%r11,8), %r14

    leaq    1(%rax), %r11
    imulq   %r8, %r11
    leaq    (%rcx,%r11,8), %r15

    movq    %rax, %r11
    imulq   %r8, %r11
    leaq    (%rdx,%r11,8), %r12

    # Handle interior columns: j = 1 to n-2
    movq    $1, %rbx           # j = 1
.Lj2:
    cmpq    %r9, %rbx
    jg      .Lend_j2

    movsd   (%r14,%rbx,8), %xmm0     # B[i*n+j]
    addsd   -8(%r14,%rbx,8), %xmm0   # + B[i*n+j-1]
    addsd   8(%r14,%rbx,8), %xmm0    # + B[i*n+j+1]
    addsd   (%r15,%rbx,8), %xmm0     # + B[(i+1)*n+j]
    addsd   (%r13,%rbx,8), %xmm0     # + B[(i-1)*n+j]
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
    popq    %rbp
    ret
.size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lf02:
    .double 0.2
