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

    # Store alpha and beta
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    # Broadcast beta for later vectorization (but we'll use scalar for simplicity)
    # We'll handle both alpha and beta in the main loop

    # Main loop over i
    xorl    %r12d, %r12d          # i = 0
.Li_loop:
    cmpq    %rdi, %r12
    jge     .Ldone
    
    # For each i, loop over j
    xorl    %r13d, %r13d          # j = 0
.Lj_loop:
    cmpq    %rsi, %r13
    jge     .Li_next
    
    # Compute C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*B[k][j]
    
    # Address of C[i][j]
    movq    %r12, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax
    leaq    (%rcx, %rax, 8), %r10   # &C[i][j]
    
    # Load C[i][j] and scale by beta
    vmovsd  (%r10), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0    # beta * C[i][j]
    vmovsd  %xmm0, %xmm13           # save in xmm13
    
    # Compute A row pointer: &A[i][0]
    movq    %r12, %rax
    imulq   %rdx, %rax
    leaq    (%r8, %rax, 8), %r14    # &A[i][0]
    
    # Compute B column pointer base: &B[0][j]
    leaq    (%r9, %r13, 8), %r15    # &B[0][j], stride is nj*8
    
    # Dot product over k
    xorl    %r11d, %r11d           # k = 0
    vxorpd  %xmm1, %xmm1, %xmm1    # acc = 0.0
.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lk_done
    
    # Load A[i][k]
    vmovsd  (%r14), %xmm2
    # Load B[k][j]: address = B + (k*nj + j)*8 = r9 + k*nj*8 + j*8
    movq    %r11, %rax
    imulq   %rsi, %rax              # k*nj
    shlq    $3, %rax                # *8
    addq    %r9, %rax
    addq    %r13, %rax              # + j
    shlq    $3, %rax                # *8? Wait, this is wrong. Let me redo.
    
    # Actually, B[k][j] = *(B + k*nj + j). Element size is 8 bytes.
    # So address = r9 + (k*nj + j)*8 = r9 + k*nj*8 + j*8
    # We can compute: movq %r11, %rax; imulq %rsi, %rax; shlq $3, %rax; addq %r9, %rax; addq %r15, %rax - but %r15 is already = r9 + j*8.
    # Simpler: use %r15 as base for B column, and add k*nj*8.
    # But let's just compute directly:
    movq    %r11, %rax
    imulq   %rsi, %rax              # k*nj
    shlq    $3, %rax                # k*nj*8
    leaq    (%r9, %rax), %rbx       # B + k*nj*8
    movq    %r13, %rax
    shlq    $3, %rax                # j*8
    addq    %rax, %rbx              # B + (k*nj + j)*8 = &B[k][j]
    vmovsd  (%rbx), %xmm3
    
    vmulsd  %xmm2, %xmm3, %xmm2     # a_ik * b_kj
    vaddsd  %xmm2, %xmm1, %xmm1     # acc += a_ik * b_kj
    
    addq    $8, %r14                # A[i][k+1]
    incq    %r11
    jmp     .Lk_loop
    
.Lk_done:
    # acc = alpha * acc
    vmulsd  %xmm14, %xmm1, %xmm1
    # C = beta*C + alpha*acc
    vaddsd  %xmm13, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)
    
    incq    %r13
    jmp     .Lj_loop
    
.Li_next:
    incq    %r12
    jmp     .Li_loop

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
