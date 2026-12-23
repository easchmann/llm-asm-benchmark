    .text
    .globl trmm
    .type trmm, @function

trmm:
    # System V: %rdi=m, %rsi=n, %xmm0=alpha, %rdx=A, %rcx=B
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

    # Save alpha in a register we can keep
    movsd   %xmm0, -16(%rbp)   # local alpha
    
    movq    %rdi, %r14    # r14 = m
    movq    %rsi, %r13    # r13 = n
    movq    %rdx, %r12    # r12 = A
    movq    %rcx, %rbx    # rbx = B

    testq   %r14, %r14
    jle     .Lret

    # i = 0 to m-1
    movq    $0, %r8
.Li_loop:
    # For row i = r8, compute new B[i][j] for all j.
    # First, set up: we need to compute S[j] = sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    # then B[i][j] = alpha * (B[i][j] + S[j])
    
    # If i == m-1, the sum is empty (0), so B[i][j] = alpha * B[i][j]
    cmpq    %r14, %r8
    je      .L_i_last_row
    
    # We'll process columns j in chunks of 8 using AVX.
    # j = 0
    movq    $0, %r9
.Lj_loop:
    # How many columns remain?
    movq    %r13, %rax
    subq    %r9, %rax
    cmpq    $8, %rax
    jb      .Lj_scalar
    
    # Vectorized: 8 columns starting at r9
    # Accumulate S in ymm0
    vpxor   %ymm0, %ymm0, %ymm0
    
    # k = i+1 to m-1
    movq    %r8, %r10
    addq    $1, %r10
.Lk_vec_loop:
    cmpq    %r14, %r10
    jge     .Lk_vec_done
    
    # Load A[k][i]: address = r12 + k*m + i
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r8, %rax
    leaq    (%r12, %rax), %rax
    movsd   (%rax), %xmm1
    
    # Broadcast xmm1 to ymm1
    vbroadcastsd %xmm1, %ymm1
    
    # Load B[k][j:j+8]: address = rbx + k*n + j
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    leaq    (%rbx, %rax), %rax
    vmovapd (%rax), %ymm2
    
    # ymm0 += ymm1 * ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    
    addq    $1, %r10
    jmp     .Lk_vec_loop
.Lk_vec_done:
    
    # Now ymm0 = S[j:j+8]
    # Load B[i][j:j+8]
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    leaq    (%rbx, %rax), %rax
    vmovapd (%rax), %ymm1
    
    # ymm1 = B[i][j:j+8] + S
    vaddpd  %ymm0, %ymm1, %ymm1
    
    # Load alpha
    movsd   -16(%rbp), %xmm2
    vbroadcastsd %xmm2, %ymm2
    
    # ymm1 = alpha * (B[i][j:j+8] + S)
    vmulpd  %ymm2, %ymm1, %ymm1
    
    # Store back to B[i][j:j+8]
    vmovapd %ymm1, (%rax)
    
    addq    $8, %r9
    cmpq    %r13, %r9
    jl      .Lj_loop
    jmp     .Lnext_i
.Lj_scalar:
    # Scalar remaining columns
.Lj_scalar_loop:
    cmpq    %r13, %r9
    jge     .Lnext_i
    
    # S = 0.0
    movsd   $0, %xmm0
    movq    %r8, %r10
    addq    $1, %r10
.Lk_scalar_loop:
    cmpq    %r14, %r10
    jge     .Lk_scalar_done
    
    # Load A[k][i]
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r8, %rax
    leaq    (%r12, %rax), %rax
    movsd   (%rax), %xmm1
    
    # Load B[k][j]
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    leaq    (%rbx, %rax), %rax
    movsd   (%rax), %xmm2
    
    # S += A[k][i] * B[k][j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    addq    $1, %r10
    jmp     .Lk_scalar_loop
.Lk_scalar_done:
    
    # Load B[i][j]
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    leaq    (%rbx, %rax), %rax
    
    # B[i][j] = alpha * (B[i][j] + S)
    movsd   (%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   -16(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, (%rax)
    
    addq    $1, %r9
    jmp     .Lj_scalar_loop

.Lnext_i:
    addq    $1, %r8
    cmpq    %r14, %r8
    jl      .Li_loop
    jmp     .Lret

.L_i_last_row:
    # i == m-1: B[i][j] = alpha * B[i][j] for all j
    movq    $0, %r9
.Lj_loop_last:
    movq    %r13, %rax
    subq    %r9, %rax
    cmpq    $8, %rax
    jb      .Lj_scalar_last
    
    # Vectorized
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    leaq    (%rbx, %rax), %rax
    vmovapd (%rax), %ymm0
    
    movsd   -16(%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovapd %ymm0, (%rax)
    
    addq    $8, %r9
    cmpq    %r13, %r9
    jl      .Lj_loop_last
    jmp     .Lret
.Lj_scalar_last:
.Lj_scalar_last_loop:
    cmpq    %r13, %r9
    jge     .Lret
    
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    leaq    (%rbx, %rax), %rax
    movsd   (%rax), %xmm0
    movsd   -16(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rax)
    
    addq    $1, %r9
    jmp     .Lj_scalar_last_loop

.Lret:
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
