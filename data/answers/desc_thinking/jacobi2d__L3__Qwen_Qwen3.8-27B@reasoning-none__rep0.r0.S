# x86-64 AT&T syntax, GNU assembler
# void jacobi2d(long tsteps, long n, double *A, double *B)

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# Constant: 0.2 as double
    .align 8
.LC0:
    .quad 0x3FC999999999999A   # 0.2

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    
    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B
    
    movq    %rdx, %r13      # r13 = A (constant)
    movq    %rcx, %rbx      # rbx = B (constant)
    movq    %rsi, %r14      # r14 = n
    movq    %rdi, %r12      # r12 = tsteps (outer loop counter)
    
    leaq    -2(%r14), %r15  # r15 = n-2
    
    # If n < 3, no interior. But spec says n >= 3.
    
.Louter_loop:
    cmpq    $0, %r12
    je      .Ldone
    
    # Pass 1: source = A (r13), dest = B (rbx)
    movq    $1, %r10        # i = 1
    
.Lpass1_i_loop:
    cmpq    %r15, %r10
    ja      .Lpass1_done    # i > n-2, done
    
    # Compute row offsets
    movq    %r10, %r11
    imulq   %r14, %r11      # r11 = i * n
    
    # (i-1) * n
    movq    %r10, %r9
    leaq    -1(%r9), %r9
    imulq   %r14, %r9       # r9 = (i-1)*n
    
    # (i+1) * n
    movq    %r10, %r8
    leaq    1(%r8), %r8
    imulq   %r14, %r8       # r8 = (i+1)*n
    
    # Row pointers
    leaq    (%r13,%r11), %rax   # rax = &A[i][0]
    leaq    (%r13,%r9), %rcx    # rcx = &A[i-1][0]
    leaq    (%r13,%r8), %rdi    # rdi = &A[i+1][0]
    leaq    (%rbx,%r11), %rsi   # rsi = &B[i][0]
    
    # j = 1
    movq    $1, %rdx        # rdx = j
    
.Lpass1_j_loop:
    cmpq    %r15, %rdx
    ja      .Lpass1_j_done
    
    # Load 5 values
    movsd   0(%rax,%rdx,8), %xmm0    # A[i][j]
    movsd   -8(%rax,%rdx,8), %xmm1   # A[i][j-1]
    movsd   8(%rax,%rdx,8), %xmm2    # A[i][j+1]
    movsd   0(%rcx,%rdx,8), %xmm3    # A[i-1][j]
    movsd   0(%rdi,%rdx,8), %xmm4    # A[i+1][j]
    
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    
    mulsd   .LC0(%rip), %xmm0
    
    movsd   %xmm0, 0(%rsi,%rdx,8)
    
    incq    %rdx
    jmp     .Lpass1_j_loop
    
.Lpass1_j_done:
    incq    %r10
    jmp     .Lpass1_i_loop
    
.Lpass1_done:
    # Pass 2: source = B (rbx), dest = A (r13)
    movq    $1, %r10        # i = 1
    
.Lpass2_i_loop:
    cmpq    %r15, %r10
    ja      .Lpass2_done    # i > n-2, done
    
    # Compute row offsets
    movq    %r10, %r11
    imulq   %r14, %r11      # r11 = i * n
    
    movq    %r10, %r9
    leaq    -1(%r9), %r9
    imulq   %r14, %r9       # r9 = (i-1)*n
    
    movq    %r10, %r8
    leaq    1(%r8), %r8
    imulq   %r14, %r8       # r8 = (i+1)*n
    
    # Row pointers (source = B, dest = A)
    leaq    (%rbx,%r11), %rax   # rax = &B[i][0] (source row i)
    leaq    (%rbx,%r9), %rcx    # rcx = &B[i-1][0]
    leaq    (%rbx,%r8), %rdi    # rdi = &B[i+1][0]
    leaq    (%r13,%r11), %rsi   # rsi = &A[i][0] (dest)
    
    movq    $1, %rdx        # j = 1
    
.Lpass2_j_loop:
    cmpq    %r15, %rdx
    ja      .Lpass2_j_done
    
    movsd   0(%rax,%rdx,8), %xmm0    # B[i][j]
    movsd   -8(%rax,%rdx,8), %xmm1   # B[i][j-1]
    movsd   8(%rax,%rdx,8), %xmm2    # B[i][j+1]
    movsd   0(%rcx,%rdx,8), %xmm3    # B[i-1][j]
    movsd   0(%rdi,%rdx,8), %xmm4    # B[i+1][j]
    
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    
    mulsd   .LC0(%rip), %xmm0
    
    movsd   %xmm0, 0(%rsi,%rdx,8)
    
    incq    %rdx
    jmp     .Lpass2_j_loop
    
.Lpass2_j_done:
    incq    %r10
    jmp     .Lpass2_i_loop
    
.Lpass2_done:
    decq    %r12
    jmp     .Louter_loop
    
.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    
    .size jacobi2d, .-jacobi2d
