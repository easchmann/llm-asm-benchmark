# trmm.S - Compute B = alpha * A^T * B
# A is unit lower triangular (diagonal = 1, only below diagonal stored)
# B is m x n, row-major

    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# Arguments: 
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save arguments
    movq    %rdi, %r8               # r8 = m
    movq    %rsi, %r9               # r9 = n
    movsd   %xmm0, %xmm15           # save alpha
    
    # Loop over columns of B (j from 0 to n-1)
    xorq    %r13, %r13              # r13 = j
.Lcol_loop:
    cmpq    %r9, %r13
    jge     .Ldone
    
    # For each column j, compute new B[i][j] for i from m-1 down to 0
    # B_new[i][j] = alpha * (B_old[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B_new[k][j])
    # Note: we use B_new[k][j] for k>i since those are already computed
    
    movq    %r8, %r10               # r10 = i, starts at m-1
    decq    %r10                    # i = m-1
.Li_loop:
    cmpq    $0, %r10
    jl      .Lnext_col
    
    # Compute index for B[i][j] = i*n + j
    movq    %r10, %r11
    imulq   %r9, %r11
    addq    %r13, %r11              # r11 = i*n + j
    
    # Load B[i][j] into xmm0 as initial accumulator
    movq    %rcx, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   (%rax), %xmm0           # acc = B_old[i][j]
    
    # Loop over k from i+1 to m-1
    movq    %r10, %r12              # r12 = k
    incq    %r12                    # k = i+1
.Lk_loop:
    cmpq    %r8, %r12
    jge     .Lk_done
    
    # Compute A[k][i] = A[k*m + i]
    movq    %r12, %r14
    imulq   %r8, %r14
    addq    %r10, %r14              # r14 = k*m + i
    movq    %rdx, %rbx
    movsd   (%rbx,%r14,8), %xmm1    # xmm1 = A[k][i]
    
    # Compute B[k][j] = B[k*n + j]
    movq    %r12, %r14
    imulq   %r9, %r14
    addq    %r13, %r14              # r14 = k*n + j
    movq    %rcx, %rbx
    movsd   (%rbx,%r14,8), %xmm2    # xmm2 = B[k][j]
    
    # acc += A[k][i] * B[k][j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %r12
    jmp     .Lk_loop
    
.Lk_done:
    # Multiply acc by alpha
    mulsd   %xmm15, %xmm0
    
    # Store result back to B[i][j]
    movq    %rcx, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   %xmm0, (%rax)
    
    decq    %r10
    jmp     .Li_loop
    
.Lnext_col:
    incq    %r13
    jmp     .Lcol_loop
    
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
