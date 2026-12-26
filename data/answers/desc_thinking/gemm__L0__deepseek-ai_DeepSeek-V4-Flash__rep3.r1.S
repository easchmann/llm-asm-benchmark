.text
.globl gemm
.type gemm, @function

gemm:
    # System V calling convention:
    # rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta
    # rcx=C, r8=A, r9=B
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save parameters in callee-saved registers
    movq %rdi, %r12          # r12 = ni
    movq %rsi, %r13          # r13 = nj
    movq %rdx, %r14          # r14 = nk
    # xmm0 = alpha, xmm1 = beta
    movq %rcx, %r15          # r15 = C
    # r8 = A, r9 = B - these are caller-saved but we'll save them
    movq %r8, %rbx           # rbx = A
    # Save B in a stack slot
    pushq %r9                # stack has B at 0(%rsp)

    # Broadcast beta to all lanes
    vbroadcastsd %xmm1, %ymm2    # ymm2 = [beta, beta, beta, beta]
    vbroadcastsd %xmm0, %ymm0    # ymm0 = [alpha, alpha, alpha, alpha]
    
    # Compute row stride: nj * 8 bytes
    movq %r13, %rax
    shlq $3, %rax            # rax = nj * 8
    movq %rax, %r8           # r8 = row_stride_bytes
    
    # Main loop over i
    xorq %r9, %r9            # i = 0
.Li_loop:
    cmpq %r12, %r9
    jge .Ldone
    
    # C_i = C + i * nj * 8
    movq %r9, %rax
    imulq %r8, %rax
    leaq (%r15,%rax), %r10   # r10 = &C[i][0]
    
    # Beta scaling of row C_i
    xorq %r11, %r11          # j = 0
.Lbeta_loop:
    cmpq %r13, %r11
    jge .Lbeta_done
    # Check if we can do 4 elements at once
    leaq 4(%r11), %rax
    cmpq %r13, %rax
    jg .Lbeta_scalar
    
    vmovupd (%r10,%r11,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%r11,8)
    addq $4, %r11
    jmp .Lbeta_loop
    
.Lbeta_scalar:
    movsd (%r10,%r11,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%r10,%r11,8)
    incq %r11
    cmpq %r13, %r11
    jl .Lbeta_scalar
    
.Lbeta_done:
    # A_ik accumulation loop
    xorq %rcx, %rcx          # k = 0
.Lk_loop:
    cmpq %r14, %rcx
    jge .Lk_done
    
    # Compute A[i][k]
    movq %r9, %rax
    imulq %r14, %rax
    addq %rcx, %rax
    vmovsd (%rbx,%rax,8), %xmm4   # xmm4 = A[i][k]
    vbroadcastsd %xmm4, %ymm4     # ymm4 = [A[i][k]]*4
    vmulpd %ymm0, %ymm4, %ymm4    # ymm4 = [alpha * A[i][k]]*4
    
    # Get B row pointer: B[k][0]
    movq %rcx, %rax
    imulq %r8, %rax
    movq (%rsp), %rdx        # rdx = B
    leaq (%rdx,%rax), %rdx   # rdx = &B[k][0]
    
    # Inner j loop for this k
    xorq %r11, %r11          # j = 0
.Lj_loop:
    cmpq %r13, %r11
    jge .Lj_done
    # Vectorized 4-at-a-time
    leaq 4(%r11), %rax
    cmpq %r13, %rax
    jg .Lj_scalar
    
    vmovupd (%r10,%r11,8), %ymm5     # load C[i][j..j+3]
    vmovupd (%rdx,%r11,8), %ymm6     # load B[k][j..j+3]
    vmulpd %ymm4, %ymm6, %ymm6       # B * (alpha*A[i][k])
    vaddpd %ymm6, %ymm5, %ymm5       # C += B * (alpha*A[i][k])
    vmovupd %ymm5, (%r10,%r11,8)     # store back
    addq $4, %r11
    jmp .Lj_loop
    
.Lj_scalar:
    movsd (%rdx,%r11,8), %xmm5       # B[k][j]
    mulsd %xmm4, %xmm5               # B * (alpha*A[i][k])
    movsd (%r10,%r11,8), %xmm6       # C[i][j]
    addsd %xmm5, %xmm6               # C += B*(alpha*A)
    movsd %xmm6, (%r10,%r11,8)       # store
    incq %r11
    cmpq %r13, %r11
    jl .Lj_scalar
    
.Lj_done:
    incq %rcx
    jmp .Lk_loop
    
.Lk_done:
    incq %r9
    jmp .Li_loop
    
.Ldone:
    addq $8, %rsp            # remove saved B
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gemm, .-gemm
