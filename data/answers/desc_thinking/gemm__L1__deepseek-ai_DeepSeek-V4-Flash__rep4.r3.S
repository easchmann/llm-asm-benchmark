    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B
    
    # Save parameters
    movq    %rdi, %r13          # r13 = ni
    movq    %rsi, %r14          # r14 = nj
    movq    %rdx, %r15          # r15 = nk
    movq    %rcx, %r10          # r10 = C
    movq    %r8,  %r11          # r11 = A
    movq    %r9,  %r12          # r12 = B
    
    # Save alpha and beta on stack
    movsd   %xmm0, 0(%rsp)      # alpha
    movsd   %xmm1, 8(%rsp)      # beta
    
    xorl    %ebx, %ebx          # i = 0
    
.Lrow_loop:
    cmpq    %r13, %rbx
    jge     .Ldone
    
    # Compute C_row = C + i*nj
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%r10, %rax, 8), %rbp    # rbp = C_row
    
    # Compute A_row = A + i*nk
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r11, %rax, 8), %rdi    # rdi = A_row
    
    # First: multiply C row by beta
    movq    %rbp, %rcx              # rcx = C_row pointer
    movq    %r14, %rdx              # rdx = nj
    
    # Vectorized beta multiplication (8 at a time)
    cmpq    $8, %rdx
    jl      .Lbeta_scalar
    
    vmovsd  8(%rsp), %xmm0          # beta
    vbroadcastsd %xmm0, %ymm6
    movq    %rdx, %rax
    shrq    $3, %rax
    andq    $7, %rdx
    
.Lbeta_vec:
    testq   %rax, %rax
    jz      .Lbeta_vec_done
    vmovupd (%rcx), %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $64, %rcx
    decq    %rax
    jmp     .Lbeta_vec
.Lbeta_vec_done:
    
.Lbeta_scalar:
    testq   %rdx, %rdx
    jz      .Lbeta_done
    vmovsd  8(%rsp), %xmm1          # beta
.Lbeta_scalar_loop:
    vmovsd  (%rcx), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %rdx
    jnz     .Lbeta_scalar_loop
.Lbeta_done:
    
    # Now do the main computation: for each k, add alpha*A[i][k]*B[k][j] to C[i][j]
    xorl    %r8d, %r8d              # k = 0
    movq    %rbp, %rcx              # rcx = C_row (reset)
    
.Lk_loop:
    cmpq    %r15, %r8
    jge     .Lk_done
    
    # Load A[i][k] and multiply by alpha
    vmovsd  (%rdi), %xmm0           # A[i][k]
    vmulsd  0(%rsp), %xmm0, %xmm0   # alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm5       # broadcast alpha*A[i][k]
    
    # Compute B_row = B + k*nj
    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%r12, %rax, 8), %r9    # r9 = B + k*nj
    
    # Add to C row
    movq    %r14, %rdx              # nj
    movq    %rbp, %rcx              # C_row pointer
    
    cmpq    $8, %rdx
    jl      .Ladd_scalar
    
    movq    %rdx, %rax
    shrq    $3, %rax
    andq    $7, %rdx
    
.Ladd_vec_loop:
    testq   %rax, %rax
    jz      .Ladd_vec_done
    vmovupd (%r9), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd (%rcx), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $64, %r9
    addq    $64, %rcx
    decq    %rax
    jmp     .Ladd_vec_loop
.Ladd_vec_done:
    
.Ladd_scalar:
    testq   %rdx, %rdx
    jz      .Ladd_done
.Ladd_scalar_loop:
    vmovsd  (%r9), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0     # alpha*A[i][k] * B[k][j] (scalar multiplication)
    vmovsd  (%rcx), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)
    addq    $8, %r9
    addq    $8, %rcx
    decq    %rdx
    jnz     .Ladd_scalar_loop
    
.Ladd_done:
    incq    %r8
    addq    $8, %rdi                # advance A row pointer
    jmp     .Lk_loop
    
.Lk_done:
    incq    %rbx
    jmp     .Lrow_loop
    
.Ldone:
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
