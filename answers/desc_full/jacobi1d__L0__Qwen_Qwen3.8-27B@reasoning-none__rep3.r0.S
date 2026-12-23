    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .section .rodata
.LC_1_3:
    .value 0x3FC5555555555555  # 1.0/3.0

    .text
jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    movq    %rdx, %r12      # r12 = A
    movq    %rcx, %r13      # r13 = B
    movq    %rsi, %r14      # r14 = n
    movq    %rdi, %r15      # r15 = tsteps (remaining)
    
    # Load 1/3.0
    movsd   .LC_1_3(%rip), %xmm0
    
    testq   %r15, %r15
    jle     .Lend_func
    
.Louter:
    # Pass 1: for i = 1 to n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # i goes from 1 to n-2, so i < n-1, i.e., i <= n-2
    # Number of iterations: n-2
    testq   %r14, %r14
    # n >= 3, so n-2 >= 1
    leaq    -2(%r14), %rbx      # rbx = n-2, last value of i
    movq    $1, %r11            # r11 = i, start at 1
    
    # If n-2 < 1, skip (but n>=3 so this won't happen)
    cmpq    $1, %rbx
    jl      .Lpass2
    
.Lpass1_loop:
    # i = %r11
    # A[i-1], A[i], A[i+1]
    # A + 8*(i-1), A + 8*i, A + 8*(i+1)
    movq    %r11, %r10
    leaq    -8(%r12, %r10, 8), %rax     # A[i-1]
    leaq    8(%r12, %r10, 8), %rcx      # A[i+1]
    leaq    (%r12, %r10, 8), %r8        # A[i]
    
    movsd   (%rax), %xmm1     # A[i-1]
    movsd   (%r8), %xmm2      # A[i]
    movsd   (%rcx), %xmm3     # A[i+1]
    
    addsd   %xmm2, %xmm1      # A[i-1] + A[i]
    addsd   %xmm3, %xmm1      # + A[i+1]
    mulsd   %xmm0, %xmm1      # / 3.0
    
    leaq    8(%r13, %r10, 8), %r9       # B[i]
    movsd   %xmm1, (%r9)
    
    incq    %r11
    cmpq    %rbx, %r11
    jle     .Lpass1_loop
    
.Lpass2:
    # Pass 2: for i = 1 to n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movq    $1, %r11
    
    cmpq    $1, %rbx
    jl      .Louter_end
    
.Lpass2_loop:
    movq    %r11, %r10
    leaq    -8(%r13, %r10, 8), %rax     # B[i-1]
    leaq    8(%r13, %r10, 8), %rcx      # B[i+1]
    leaq    (%r13, %r10, 8), %r8        # B[i]
    
    movsd   (%rax), %xmm1     # B[i-1]
    movsd   (%r8), %xmm2      # B[i]
    movsd   (%rcx), %xmm3     # B[i+1]
    
    addsd   %xmm2, %xmm1      # B[i-1] + B[i]
    addsd   %xmm3, %xmm1      # + B[i+1]
    mulsd   %xmm0, %xmm1      # / 3.0
    
    leaq    8(%r12, %r10, 8), %r9       # A[i]
    movsd   %xmm1, (%r9)
    
    incq    %r11
    cmpq    %rbx, %r11
    jle     .Lpass2_loop
    
.Louter_end:
    decq    %r15
    testq   %r15, %r15
    jg      .Louter
    
.Lend_func:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    
    .size jacobi1d, .-jacobi1d
