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
    movq    rbx, rsi
    andq    rbx, $-4
    
    # ymm5 = beta broadcast to 4 doubles
    vbroadcastsd ymm5, xmm1
    
    # Outer loop: for each row i
row_loop:
    testq   rdi, rdi
    jle     .Ldone
    
    # rcx points to C[i,0], r8 points to A[i,0]
    # Save current C row pointer and A row pointer
    movq    r12, rcx          # C[i,0]
    movq    r13, r8           # A[i,0]
    
    # Scale row C[i,0..nj-1] by beta
    # Vector part: j from 0 to rbx step 4
    movq    rax, $0
.Lbeta_vec:
    cmpq    rax, rbx
    jge     .Lbeta_scalar
    # C[i, j..j+3] *= beta
    vmulsd  ymm3, ymm5, (rcx, rax, 8)
    vmovsd  (rcx, rax, 8), ymm3
    addq    rax, $4
    jmp     .Lbeta_vec
.Lbeta_scalar:
    # Scalar part: j from rbx to nj step 1
    cmpq    rax, rsi
    jge     .Lbeta_done
    # C[i, j] *= beta
    vmulsd  xmm3, xmm1, (rcx, rax, 8)
    vmovsd  (rcx, rax, 8), xmm3
    addq    rax, $1
    jmp     .Lbeta_scalar
.Lbeta_done:
    
    # Inner k loop: for k = 0 to nk-1
    movq    r11, $0            # k
    movq    r10, r9           # B row pointer (row k)
.Lk_loop:
    cmpq    r11, rdx
    jge     .Lk_done
    
    # s = alpha * A[i][k]
    # A[i][k] is at r13 + 8*k
    vmulsd  xmm3, xmm0, (r13, r11, 8)
    vbroadcastsd ymm2, xmm3
    
    # For this k, C[i,j] += s * B[k][j] for j = 0..nj-1
    # Vector part: j from 0 to rbx step 4
    movq    rax, $0
.Lk_vec:
    cmpq    rax, rbx
    jge     .Lk_scalar
    # C[i, j..j+3] += s * B[k, j..j+3]
    vmulsd  ymm3, ymm2, (r10, rax, 8)
    vaddsd  ymm4, (rcx, rax, 8), ymm3
    vmovsd  (rcx, rax, 8), ymm4
    addq    rax, $4
    jmp     .Lk_vec
.Lk_scalar:
    # Scalar part: j from rbx to nj step 1
    cmpq    rax, rsi
    jge     .Lk_scalar_done
    # C[i, j] += s * B[k, j]
    vmulsd  xmm3, xmm0, (r13, r11, 8)
    vmulsd  xmm3, xmm3, (r10, rax, 8)
    vaddsd  xmm4, (rcx, rax, 8), xmm3
    vmovsd  (rcx, rax, 8), xmm4
    addq    rax, $1
    jmp     .Lk_scalar
.Lk_scalar_done:
    
    # Advance B row pointer: B[k+1,0] = B[k,0] + 8*nj
    leaq    r10, [r10, rsi, 8]
    
    addq    r11, $1
    jmp     .Lk_loop
.Lk_done:
    
    # Advance to next row: C[i+1,0] = C[i,0] + 8*nj, A[i+1,0] = A[i,0] + 8*nk
    leaq    rcx, [rcx, rsi, 8]
    leaq    r8,  [r8,  rdx, 8]
    
    decq    rdi
    jmp     row_loop

.Ldone:
    popq    rbx
    vzeroupper
    ret

    .size gemm, .-gemm
