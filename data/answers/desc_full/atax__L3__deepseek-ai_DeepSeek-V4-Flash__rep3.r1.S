    .text
    .globl atax
    .type atax, @function

atax:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp
    
    # Save m, n
    movq    %rdi, %r15          # r15 = m
    movq    %rsi, %r14          # r14 = n
    
    # Compute tmp = A * x   (m × n) * (n) = (m)
    xorl    %r13d, %r13d        # i = 0
.Ltmp_loop:
    cmpq    %r15, %r13          # if i >= m, done
    jge    .Ltmp_done
    
    # dot product for row i
    xorl    %r12d, %r12d        # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # sum = 0
    
    # pointer to A[i][0]
    movq    %r13, %rax
    imulq   %r14, %rax
    leaq    (%rdx, %rax, 8), %rbx  # rbx = &A[i][0]
    
    # pointer to x[0]
    movq    %rcx, %rsi
    
.Ldot_loop:
    cmpq    %r14, %r12          # if j >= n, done
    jge    .Ldot_done
    
    # Check if we can process 4 doubles (AVX2)
    movq    %r14, %rax
    subq    %r12, %rax
    cmpq    $4, %rax
    jl     .Ldot_scalar
    
    # Vectorized: 4 doubles
    vmovupd (%rbx), %ymm1        # Load 4 A values
    vmovupd (%rsi), %ymm2        # Load 4 x values
    vfmadd231pd %ymm2, %ymm1, %ymm0  # sum += A*x
    
    addq    $32, %rbx
    addq    $32, %rsi
    addq    $4, %r12
    jmp    .Ldot_loop
    
.Ldot_scalar:
    # Scalar path for remaining elements
    vmovsd  (%rbx), %xmm1
    vmulsd  (%rsi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    addq    $8, %rbx
    addq    $8, %rsi
    incq    %r12
    jmp    .Ldot_loop
    
.Ldot_done:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    
    # Store to tmp[i]
    vmovsd  %xmm0, (%r9, %r13, 8)
    
    incq    %r13
    jmp    .Ltmp_loop
    
.Ltmp_done:
    # Compute y = A^T * tmp   (n × m) * (m) = (n)
    xorl    %r13d, %r13d        # j = 0
.Ly_loop:
    cmpq    %r14, %r13          # if j >= n, done
    jge    .Ly_done
    
    xorl    %r12d, %r12d        # i = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # sum = 0
    
    # Pointer to A[0][j]
    movq    %r12, %rax
    imulq   %r14, %rax
    addq    %r13, %rax
    leaq    (%rdx, %rax, 8), %rbx  # rbx = &A[i][j]
    
    # Pointer to tmp[0]
    movq    %r9, %rsi
    
.Ly_dot_loop:
    cmpq    %r15, %r12          # if i >= m, done
    jge    .Ly_dot_done
    
    # Check if we can process 4 doubles
    movq    %r15, %rax
    subq    %r12, %rax
    cmpq    $4, %rax
    jl     .Ly_dot_scalar
    
    # Vectorized: process 4 rows at once, each with stride n
    # Build vector of A values at positions (i,j), (i+1,j), (i+2,j), (i+3,j)
    movq    %r12, %rbx          # rbx = i
    imulq   %r14, %rbx          # rbx = i * n
    addq    %r13, %rbx          # rbx = i*n + j
    leaq    (%rdx, %rbx, 8), %rcx  # rcx = &A[i][j]
    
    # Load 4 tmp values
    vmovupd (%rsi), %ymm2       # load tmp[i..i+3]
    
    # Load A values with stride n
    vmovsd  (%rcx), %xmm4                 # A[i][j]
    vmovsd  (%rcx, %r14, 8), %xmm5        # A[i+1][j]
    movq    %r14, %rax
    shlq    $1, %rax
    vmovsd  (%rcx, %rax, 8), %xmm6        # A[i+2][j]
    addq    %r14, %rax
    vmovsd  (%rcx, %rax, 8), %xmm7        # A[i+3][j]
    
    # Build vector [A0, A1, A2, A3]
    vunpcklpd %xmm5, %xmm4, %xmm1
    vunpcklpd %xmm7, %xmm6, %xmm3
    vinsertf128 $1, %xmm3, %ymm1, %ymm1
    
    # multiply tmp * A
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    addq    $4, %r12
    addq    $32, %rsi
    jmp    .Ly_dot_loop
    
.Ly_dot_scalar:
    # Scalar path
    vmovsd  (%rbx), %xmm1
    vmulsd  (%rsi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    addq    $8, %rsi            # next tmp
    # advance A to next row (add n elements)
    movq    %rbx, %rax
    subq    %r13, %rax
    addq    %r14, %rax
    addq    %r13, %rax
    leaq    (%rdx, %rax, 8), %rbx
    incq    %r12
    jmp    .Ly_dot_loop
    
.Ly_dot_done:
    # Horizontal sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    
    # Store to y[j]
    vmovsd  %xmm0, (%r8, %r13, 8)
    
    incq    %r13
    jmp    .Ly_loop
    
.Ly_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
