    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, 
#           double *C, const double *A, const double *B)
#
# Arguments:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B

gemm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp

    # Store alpha and beta in XMM14, XMM15 (caller-saved, so safe here)
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    # Check if alpha == 0
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm14
    je      .Lalpha_zero
    jp      .Lhas_alpha

.Lalpha_zero:
    # alpha == 0: just C = beta * C
    vbroadcastsd %xmm15, %ymm15   # beta broadcast
    xorl    %r12d, %r12d          # i = 0
.Lzero_i:
    cmpq    %rdi, %r12
    jge     .Ldone
    xorl    %r13d, %r13d          # j = 0
    movq    %r12, %rax
    imulq   %rsi, %rax            # i * nj
    leaq    (%rcx, %rax, 8), %r14 # C[i][0]
.Lzero_j:
    cmpq    %rsi, %r13
    jge     .Lzero_i_next
    # scalar version
    vmovsd  (%r14), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14)
    addq    $8, %r14
    incq    %r13
    jmp     .Lzero_j
.Lzero_i_next:
    incq    %r12
    jmp     .Lzero_i

.Lhas_alpha:
    vbroadcastsd %xmm14, %ymm14   # alpha broadcast (for later, but we use scalar)
    vbroadcastsd %xmm15, %ymm15   # beta broadcast (for later)
    xorl    %r12d, %r12d          # i = 0
.Lmain_i:
    cmpq    %rdi, %r12
    jge     .Ldone
    xorl    %r13d, %r13d          # j = 0
.Lmain_j:
    cmpq    %rsi, %r13
    jge     .Lmain_i_next
    
    # Compute C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*B[k][j]
    # Scalar loop over k
    # Addresses: A[i][k] = A + (i*nk + k)*8
    #            B[k][j] = B + (k*nj + j)*8
    #            C[i][j] = C + (i*nj + j)*8
    
    # Load beta*C[i][j]
    movq    %r12, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax
    leaq    (%rcx, %rax, 8), %r15
    vmovsd  (%r15), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0   # beta * C[i][j]
    vmovsd  %xmm0, %xmm13          # save in xmm13
    
    # Compute dot product
    # A row pointer = A + i*nk*8
    movq    %r12, %rax
    imulq   %rdx, %rax
    leaq    (%r8, %rax, 8), %r14   # &A[i][0]
    
    # B column pointer: B + j*8, stride nj*8
    movq    %r9, %r10              # B base
    addq    %r13, %r10             # B + j
    shlq    $3, %r10               # B + j*8
    
    # Loop over k
    xorl    %r11d, %r11d           # k = 0
    vxorpd  %xmm1, %xmm1, %xmm1    # acc = 0
.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lk_done
    
    # Load A[i][k]
    vmovsd  (%r14), %xmm2
    # Load B[k][j] = B + (k*nj + j)*8
    movq    %r11, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax
    shlq    $3, %rax
    vmovsd  (%r9, %rax), %xmm3
    
    vmulsd  %xmm2, %xmm3, %xmm2   # a_ik * b_kj
    vaddsd  %xmm2, %xmm1, %xmm1   # acc += a_ik * b_kj
    
    addq    $8, %r14               # A[i][k+1]
    incq    %r11
    jmp     .Lk_loop
    
.Lk_done:
    # acc = alpha * acc
    vmulsd  %xmm14, %xmm1, %xmm1
    # C = beta*C + alpha*acc
    vaddsd  %xmm13, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15)
    
    incq    %r13
    jmp     .Lmain_j
    
.Lmain_i_next:
    incq    %r12
    jmp     .Lmain_i

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
