    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V x86-64 calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi1d:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rbp
    
    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B
    
    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B
    
    # n < 3 means no interior points, but problem says n >= 3
    # tsteps >= 1
    
    testq   %r12, %r12
    jle     .Lend
    
    # Number of interior elements: n - 2
    leaq    -2(%r13), %rbx  # rbx = n - 2 (number of interior points)
    
    testq   %rbx, %rbx
    jle     .Lend
    
.Louter:
    # For each tstep:
    #   Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i=1..n-2
    #   Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i=1..n-2
    
    # Pass 1: A -> B
    movq    %rbx, %rax      # rax = count of interior elements
    testq   %rax, %rax
    je      .Lpass2
    
    leaq    -8(%r14), %rcx  # rcx = A + 0*8 but we want A[0], A[1], A[2] starting... 
    # Actually, for i=1: need A[0], A[1], A[2]
    # Let's use three pointers: ptr_prev = A+0, ptr_cur = A+8, ptr_next = A+16
    # And write to B[1] which is B + 8
    
    movq    %r14, %rcx      # rcx = A (points to A[0])
    leaq    8(%r14), %rsi   # rsi = A + 8 = A[1]
    leaq    16(%r14), %r8   # r8 = A + 16 = A[2]
    leaq    8(%r15), %rdi   # rdi = B + 8 = B[1]
    
.Lp1_loop:
    # Load A[i-1], A[i], A[i+1]
    movsd   (%rcx), %xmm0   # A[i-1]
    movsd   (%rsi), %xmm1   # A[i]
    movsd   (%r8),  %xmm2   # A[i+1]
    
    # Sum: A[i-1] + A[i] + A[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    
    # Divide by 3
    divsd   (%rip + .Ldiv3), %xmm0
    
    # Store to B[i]
    movsd   %xmm0, (%rdi)
    
    # Advance pointers
    leaq    8(%rcx), %rcx
    leaq    8(%rsi), %rsi
    leaq    8(%r8),  %r8
    leaq    8(%rdi), %rdi
    
    decq    %rax
    jne     .Lp1_loop
    
.Lpass2:
    # Pass 2: B -> A
    movq    %rbx, %rax
    testq   %rax, %rax
    je      .Lend_outer
    
    movq    %r15, %rcx      # rcx = B (points to B[0])
    leaq    8(%r15), %rsi   # rsi = B + 8 = B[1]
    leaq    16(%r15), %r8   # r8 = B + 16 = B[2]
    leaq    8(%r14), %rdi   # rdi = A + 8 = A[1]
    
.Lp2_loop:
    # Load B[i-1], B[i], B[i+1]
    movsd   (%rcx), %xmm0   # B[i-1]
    movsd   (%rsi), %xmm1   # B[i]
    movsd   (%r8),  %xmm2   # B[i+1]
    
    # Sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    
    # Divide by 3
    divsd   (%rip + .Ldiv3), %xmm0
    
    # Store to A[i]
    movsd   %xmm0, (%rdi)
    
    # Advance pointers
    leaq    8(%rcx), %rcx
    leaq    8(%rsi), %rsi
    leaq    8(%r8),  %r8
    leaq    8(%rdi), %rdi
    
    decq    %rax
    jne     .Lp2_loop
    
.Lend_outer:
    decq    %r12
    jne     .Louter
    
.Lend:
    popq    %rbp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .align 8
.Ldiv3:
    .double 3.0

    .size jacobi1d, .-jacobi1d
