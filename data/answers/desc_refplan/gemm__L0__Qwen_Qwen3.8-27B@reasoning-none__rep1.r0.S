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
    # Preserve alpha and beta in callee-saved/our own registers
    # Actually, let's use rbp and r12 for alpha/beta storage
    # Or we can just keep them in xmm registers and use ymm for vector ops
    # Let me re-think: we need alpha and beta throughout.
    # Store them in registers. Since we can use ymm, let's broadcast early.
    
    # Save alpha and beta to memory or keep in xmm0/xmm1
    # We'll use ymm for vector operations, so we need to broadcast alpha and beta to ymm
    # But we also need scalar versions for the tail.
    
    # Let's store alpha and beta in rbp and r12 (callee-saved)
    # Actually, simpler: keep xmm0 and xmm1 as they are (caller's values)
    # and broadcast to ymm when needed.
    
    # Set up registers per plan:
    # rdi = ni (rows remaining)
    # rsi = nj (columns)
    # rdx = nk
    # rcx = C base
    # r8  = A base
    # r9  = B base
    
    # rbx = nj & -4 (aligned end for vector part)
    mov     rbx, rsi
    and     rbx, -4
    
    # ymm5 = beta broadcast to 4 doubles
    vmovsd  xmm2, xmm1
    vbroadcastsd ymm5, xmm2
    
    # Outer loop: for each row i
row_loop:
    test    rdi, rdi
    jle     .Ldone
    
    # rcx points to C[i,0], r8 points to A[i,0]
    # Save current C row pointer
    mov     r12, rcx          # C[i,0]
    mov     r13, r8           # A[i,0]
    
    # Scale row C[i,0..nj-1] by beta
    # Vector part: j from 0 to rbx step 4
    mov     rax, 0
.Lbeta_vec:
    cmp     rax, rbx
    jge     .Lbeta_scalar
    vmulsd  ymm3, ymm5, (rcx, rax, 8)
    vmovsd  (rcx, rax, 8), ymm3
    add     rax, 4
    jmp     .Lbeta_vec
.Lbeta_scalar:
    # Scalar part: j from rbx to nj step 1
    cmp     rax, rsi
    jge     .Lbeta_done
    vmulsd  xmm3, xmm1, (rcx, rax, 8)
    vmovsd  (rcx, rax, 8), xmm3
    add     rax, 1
    jmp     .Lbeta_scalar
.Lbeta_done:
    
    # Inner k loop: for k = 0 to nk-1
    mov     r11, 0            # k
    mov     r10, r9           # B row pointer (row k)
.Lk_loop:
    cmp     r11, rdx
    jge     .Lk_done
    
    # s = alpha * A[i][k] = alpha * A[i* nk + k]
    # A[i][k] is at r13 + 8*k
    vmulsd  xmm3, xmm0, (r13, r11, 8)
    vbroadcastsd ymm2, xmm3
    
    # For this k, C[i,j] += s * B[k][j] for j = 0..nj-1
    # Vector part: j from 0 to rbx step 4
    mov     rax, 0
.Lk_vec:
    cmp     rax, rbx
    jge     .Lk_scalar
    # C[i, j..j+3] += s * B[k, j..j+3]
    vmulsd  ymm3, ymm2, (r10, rax, 8)
    vaddsd  ymm4, (rcx, rax, 8), ymm3
    vmovsd  (rcx, rax, 8), ymm4
    add     rax, 4
    jmp     .Lk_vec
.Lk_scalar:
    # Scalar part: j from rbx to nj step 1
    cmp     rax, rsi
    jge     .Lk_scalar_done
    # C[i, j] += s * B[k, j]
    vmulsd  xmm3, xmm0, (r13, r11, 8)
    vmulsd  xmm3, xmm3, (r10, rax, 8)
    vaddsd  xmm4, (rcx, rax, 8), xmm3
    vmovsd  (rcx, rax, 8), xmm4
    add     rax, 1
    jmp     .Lk_scalar
.Lk_scalar_done:
    
    # Advance B row pointer: B[k+1,0] = B[k,0] + 8*nj
    lea     r10, [r10, rsi, 8]
    
    add     r11, 1
    jmp     .Lk_loop
.Lk_done:
    
    # Advance to next row: C[i+1,0] = C[i,0] + 8*nj, A[i+1,0] = A[i,0] + 8*nk
    lea     rcx, [rcx, rsi, 8]
    lea     r8,  [r8,  rdx, 8]
    
    dec     rdi
    jmp     row_loop

.Ldone:
    pop     rbx
    vzeroupper
    ret

.size gemm, .-gemm
