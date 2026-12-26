    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V x86-64:
#   rdi = ni, rsi = nj, rdx = nk
#   rcx = C, r8 = A, r9 = B
#   xmm0 = alpha, xmm1 = beta

gemm:
    push    rbx
    
    # rbx = nj & -4 (aligned end for vector part)
    movq    %rsi, %rbx
    andq    $-4, %rbx
    
    # ymm5 = beta broadcast to 4 doubles
    vbroadcastsd %xmm1, %ymm5
    
    # Outer loop: for each row i
row_loop:
    testq   %rdi, %rdi
    jle     .Ldone
    
    # rcx points to C[i,0], r8 points to A[i,0]
    # Save current C row pointer and A row pointer
    movq    %rcx, %r12          # C[i,0]
    movq    %r8, %r13           # A[i,0]
    
    # Scale row C[i,0..nj-1] by beta
    # Vector part: j from 0 to rbx step 4
    movq    $0, %rax
.Lbeta_vec:
    cmpq    %rax, %rbx
    jge     .Lbeta_scalar
    # C[i, j..j+3] *= beta
    movq    %rax, %r14
    shlq    $3, %r14
    vpmulsd (%r12, %r14, 1), %ymm5, %ymm3
    vpmovsd %ymm3, (%r12, %r14, 1)
    addq    $4, %rax
    jmp     .Lbeta_vec
.Lbeta_scalar:
    # Scalar part: j from rbx to nj step 1
    cmpq    %rax, %rsi
    jge     .Lbeta_done
    # C[i, j] *= beta
    movq    %rax, %r14
    shlq    $3, %r14
    vmulsd  (%r12, %r14, 1), %xmm1, %xmm3
    vmovsd  %xmm3, (%r12, %r14, 1)
    addq    $1, %rax
    jmp     .Lbeta_scalar
.Lbeta_done:
    
    # Inner k loop: for k = 0 to nk-1
    movq    $0, %r11            # k
    movq    %r9, %r10           # B row pointer (row k)
.Lk_loop:
    cmpq    %r11, %rdx
    jge     .Lk_done
    
    # s = alpha * A[i][k]
    # A[i][k] is at r13 + 8*k
    movq    %r11, %r14
    shlq    $3, %r14
    vmulsd  (%r13, %r14, 1), %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm2
    
    # For this k, C[i,j] += s * B[k][j] for j = 0..nj-1
    # Vector part: j from 0 to rbx step 4
    movq    $0, %rax
.Lk_vec:
    cmpq    %rax, %rbx
    jge     .Lk_scalar
    # C[i, j..j+3] += s * B[k, j..j+3]
    movq    %rax, %r14
    shlq    $3, %r14
    vpmulsd (%r10, %r14, 1), %ymm2, %ymm3
    vaddsd  (%r12, %r14, 1), %ymm3, %ymm4
    vpmovsd %ymm4, (%r12, %r14, 1)
    addq    $4, %rax
    jmp     .Lk_vec
.Lk_scalar:
    # Scalar part: j from rbx to nj step 1
    cmpq    %rax, %rsi
    jge     .Lk_scalar_done
    # C[i, j] += s * B[k, j]
    movq    %rax, %r14
    shlq    $3, %r14
    vmulsd  (%r13, %r14, 1), %xmm0, %xmm3
    vmulsd  (%r10, %r14, 1), %xmm3, %xmm3
    vaddsd  (%r12, %r14, 1), %xmm3, %xmm4
    vmovsd  %xmm4, (%r12, %r14, 1)
    addq    $1, %rax
    jmp     .Lk_scalar
.Lk_scalar_done:
    
    # Advance B row pointer: B[k+1,0] = B[k,0] + 8*nj
    leaq    (%r10, %rsi, 8), %r10
    
    addq    $1, %r11
    jmp     .Lk_loop
.Lk_done:
    
    # Advance to next row: C[i+1,0] = C[i,0] + 8*nj, A[i+1,0] = A[i,0] + 8*nk
    leaq    (%rcx, %rsi, 8), %rcx
    leaq    (%r8, %rdx, 8), %r8
    
    decq    %rdi
    jmp     row_loop

.Ldone:
    popq    %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
