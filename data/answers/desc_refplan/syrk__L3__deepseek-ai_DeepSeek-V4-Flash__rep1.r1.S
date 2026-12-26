    .text
    .globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    
    movq    %rdx, %r12          # r12 = C base
    movq    %rcx, %r13          # r13 = A base
    movq    %rsi, %rbx          # rbx = m
    andq    $-4, %rbx           # rbx = m & -4 (max multiple of 4 <= m)
    
    xorl    %edx, %edx          # rdx = i = 0
    
.Lrow_loop:
    cmpq    %rdi, %rdx
    jge     .Ldone
    
    # Compute r9 = C + i*n*8
    movq    %rdx, %rax
    imulq   %rdi, %rax          # rax = i*n
    leaq    (%r12,%rax,8), %r9  # r9 = &C[i][0]
    
    # Compute r8 = A + i*m*8
    movq    %rdx, %rax
    imulq   %rsi, %rax          # rax = i*m
    leaq    (%r13,%rax,8), %r8  # r8 = &A[i][0]
    
    xorl    %r11d, %r11d        # r11 = j = 0
    
.Lj_loop:
    cmpq    %rdx, %r11          # j <= i ?
    jg      .Lnext_i
    
    # Compute A[j] row pointer
    movq    %r11, %rax
    imulq   %rsi, %rax          # rax = j*m
    leaq    (%r13,%rax,8), %r10 # r10 = &A[j][0]
    
    # Dot product: sum_{k=0..m-1} A[i][k] * A[j][k]
    vxorpd  %ymm2, %ymm2, %ymm2  # ymm2 = 0 (vector accumulator)
    xorl    %eax, %eax           # rax = k = 0
    
    # Vector loop (4 elements at a time)
    cmpq    %rbx, %rax
    jge     .Lscalar
    
.Lvec_loop:
    vmovupd (%r8,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvec_loop
    
    # Reduce ymm2 (4 doubles) to single double in xmm5
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = high 2 doubles
    vaddpd  %xmm3, %xmm2, %xmm2     # xmm2 = sum of 4 doubles (in 2 lanes)
    vpermilpd $1, %xmm2, %xmm3      # xmm3 = high double of xmm2
    vaddsd  %xmm3, %xmm2, %xmm5     # xmm5 = total sum (scalar)
    jmp     .Lscalar_check
    
.Lscalar:
    # Handle case when rbx == 0 (no vector iterations)
    vxorpd  %xmm5, %xmm5, %xmm5     # xmm5 = 0
    
.Lscalar_check:
    # Scalar tail loop: k from rbx to m-1
    cmpq    %rsi, %rax
    jge     .Lend_dot
    
.Lscalar_loop:
    vmovsd  (%r8,%rax,8), %xmm3
    vmovsd  (%r10,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_loop
    
.Lend_dot:
    # Now xmm5 = d (dot product result)
    
    # Load C[i][j]
    movq    %r9, %rax
    movq    %r11, %rcx
    imulq   $8, %rcx, %rcx
    addq    %rcx, %rax
    vmovsd  (%rax), %xmm3        # xmm3 = C[i][j]
    
    # Compute beta * C[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3  # xmm3 = beta * C[i][j]
    
    # Compute alpha * d
    vmulsd  %xmm0, %xmm5, %xmm5  # xmm5 = alpha * d
    
    # Add them
    vaddsd  %xmm3, %xmm5, %xmm5  # xmm5 = beta*C + alpha*d
    
    # Store back
    vmovsd  %xmm5, (%rax)
    
    # Next j
    incq    %r11
    jmp     .Lj_loop
    
.Lnext_i:
    incq    %rdx                # i++
    jmp     .Lrow_loop
    
.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
