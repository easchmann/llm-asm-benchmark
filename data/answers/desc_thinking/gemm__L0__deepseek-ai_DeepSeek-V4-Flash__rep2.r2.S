    .text
    .globl  gemm
    .type   gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# Args: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

gemm:
    # Save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Store alpha and beta on stack
    sub     $16, %rsp
    vmovsd  %xmm0, 0(%rsp)    # alpha
    vmovsd  %xmm1, 8(%rsp)    # beta
    
    # Store dimensions
    mov     %rdi, %r12        # r12 = ni
    mov     %rsi, %r13        # r13 = nj
    mov     %rdx, %r14        # r14 = nk
    
    # Outer loop over rows i = 0 to ni
    xor     %r15, %r15        # r15 = i
.Li_loop:
    cmp     %r12, %r15
    jge     .Ldone
    
    # Calculate base address for row i of C: C + i*nj*8
    mov     %r15, %rax        # i
    imul    %r13, %rax        # i*nj
    lea     (%rcx,%rax,8), %rbx   # rbx = &C[i*nj]
    
    # First: multiply row i of C by beta
    vbroadcastsd 8(%rsp), %ymm3   # ymm3 = [beta,beta,beta,beta]
    xor     %rbp, %rbp        # j = 0
.Lbeta_loop:
    mov     %rbp, %rax
    add     $4, %rax
    cmp     %r13, %rax
    jg      .Lbeta_scalar
    
    # Process 4 elements
    vmovupd (%rbx,%rbp,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rbp,8)
    add     $4, %rbp
    jmp     .Lbeta_loop
    
.Lbeta_scalar:
    cmp     %r13, %rbp
    jge     .Lbeta_done
.Lbeta_scalar_loop:
    movsd   (%rbx,%rbp,8), %xmm0
    mulsd   8(%rsp), %xmm0
    movsd   %xmm0, (%rbx,%rbp,8)
    inc     %rbp
    cmp     %r13, %rbp
    jl      .Lbeta_scalar_loop
    
.Lbeta_done:
    # Now compute alpha * A[i,:] * B
    xor     %rdx, %rdx        # k = 0
.Lk_loop:
    cmp     %r14, %rdx
    jge     .Lk_done
    
    # Load alpha * A[i,k]
    mov     %r15, %rax        # i
    imul    %r14, %rax        # i*nk
    add     %rdx, %rax        # i*nk + k
    vmovsd  (%r8,%rax,8), %xmm0   # A[i,k]
    vmulsd  0(%rsp), %xmm0, %xmm0 # alpha * A[i,k]
    vbroadcastsd %xmm0, %ymm4     # ymm4 = [alpha*A[i,k] repeated]
    
    # Base address for row k of B: B + k*nj*8
    mov     %rdx, %rax        # k
    imul    %r13, %rax        # k*nj
    lea     (%r9,%rax,8), %r11    # r11 = &B[k*nj]
    
    # Loop over j
    xor     %rbp, %rbp        # j = 0
.Lacc_loop:
    mov     %rbp, %rax
    add     $4, %rax
    cmp     %r13, %rax
    jg      .Lacc_scalar
    
    # Process 4 elements
    vmovupd (%rbx,%rbp,8), %ymm0      # C[i,j..j+3]
    vmovupd (%r11,%rbp,8), %ymm1      # B[k,j..j+3]
    vmulpd  %ymm4, %ymm1, %ymm1       # alpha*A[i,k]*B[k,j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rbp,8)
    add     $4, %rbp
    jmp     .Lacc_loop
    
.Lacc_scalar:
    cmp     %r13, %rbp
    jge     .Lacc_done
    # For scalar, need to recompute A[i,k] since %rax may be clobbered
    mov     %r15, %rax        # i
    imul    %r14, %rax        # i*nk
    add     %rdx, %rax        # i*nk + k
    vmovsd  (%r8,%rax,8), %xmm2   # A[i,k]
    vmulsd  0(%rsp), %xmm2, %xmm2 # alpha*A[i,k]
.Lacc_scalar_loop:
    movsd   (%rbx,%rbp,8), %xmm0      # C[i,j]
    movsd   (%r11,%rbp,8), %xmm1      # B[k,j]
    mulsd   %xmm2, %xmm1              # alpha*A[i,k]*B[k,j]
    addsd   %xmm1, %xmm0             # C[i,j] += alpha*A[i,k]*B[k,j]
    movsd   %xmm0, (%rbx,%rbp,8)
    inc     %rbp
    cmp     %r13, %rbp
    jl      .Lacc_scalar_loop
    
.Lacc_done:
    inc     %rdx
    jmp     .Lk_loop
    
.Lk_done:
    inc     %r15
    jmp     .Li_loop
    
.Ldone:
    vzeroupper
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   gemm, .-gemm
