.text
.globl gemm
.type gemm, @function

gemm:
    # System V calling convention:
    # rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta
    # rcx=C, r8=A, r9=B
    # Stack at entry: (rsp) = return address
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save parameters
    movq %rdi, %r10          # r10 = ni
    movq %rsi, %r11          # r11 = nj
    movq %rdx, %r12          # r12 = nk
    # xmm0 = alpha, xmm1 = beta
    
    movq %rcx, %r13          # r13 = C
    movq %r8, %r14           # r14 = A
    movq %r9, %r15           # r15 = B
    
    # Broadcast beta to all lanes
    vbroadcastsd %xmm1, %ymm2    # ymm2 = [beta, beta, beta, beta]
    
    # Compute nj (store in rbx for reuse)
    movq %r11, %rbx
    shlq $3, %rbx            # rbx = nj * 8 (bytes per row)
    
    # Main loop over i
    xorq %r8, %r8            # i = 0
.Li_loop:
    cmpq %r10, %r8
    jge .Ldone
    
    # C_i = C + i * nj
    movq %r8, %rax
    imulq %rbx, %rax         # rax = i * nj * 8
    movq %r13, %r9
    addq %rax, %r9           # r9 = &C[i][0]
    
    # First: scale C row by beta
    movq %r11, %rcx          # j counter
    xorq %rdx, %rdx          # j = 0
.Lbeta_loop:
    cmpq %rcx, %rdx
    jge .Lbeta_done
    vmovupd (%r9,%rdx,8), %ymm0
    vmulpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rdx,8)
    addq $4, %rdx
    jmp .Lbeta_loop
    
.Lbeta_done:
    # Handle remainder (nj % 4) with scalar
    movq %r11, %rax
    andq $3, %rax
    movq %r11, %rcx
    subq %rax, %rcx          # rcx = nj - (nj%4)
.Lbeta_scalar:
    cmpq %r11, %rcx
    jge .Lbeta_scalar_done
    movsd (%r9,%rcx,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rcx,8)
    incq %rcx
    jmp .Lbeta_scalar
.Lbeta_scalar_done:
    
    # Now the k loop and j loop for A*B accumulation
    xorq %rcx, %rcx          # k = 0
.Lk_loop:
    cmpq %r12, %rcx
    jge .Lk_done
    
    # A_ik = A[i*nk + k]
    movq %r8, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    movq %r14, %rdx
    vmovsd (%rdx,%rax,8), %xmm3   # xmm3 = A[i][k]
    vbroadcastsd %xmm3, %ymm3     # ymm3 = [A[i][k] * alpha]
    vmulpd %ymm3, %ymm2, %ymm3    # ymm3 = [A[i][k]*alpha]*[1,1,1,1] -> actually prefactor
        
    # B row k: B[k][j]
    movq %rcx, %rax
    imulq %rbx, %rax         # rax = k*nj*8
    movq %r15, %rdx
    addq %rax, %rdx          # rdx = &B[k][0]
    
    # j loop with vectorization
    xorq %rsi, %rsi          # j = 0
.Lj_loop_vec:
    cmpq %r11, %rsi
    jge .Lj_vec_done
    # Check if we can do 4 at once
    leaq (%rsi), %rdi
    addq $4, %rdi
    cmpq %r11, %rdi
    jg .Lj_vec_tail
    
    vmovupd (%r9,%rsi,8), %ymm0
    vmovupd (%rdx,%rsi,8), %ymm1
    vmulpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rsi,8)
    addq $4, %rsi
    jmp .Lj_loop_vec
    
.Lj_vec_tail:
    # Scalar tail
.Lj_scalar:
    cmpq %r11, %rsi
    jge .Lj_scalar_done
    movsd (%rdx,%rsi,8), %xmm0
    mulsd %xmm3, %xmm0       # multiply by (A[i][k]*alpha)
    movsd (%r9,%rsi,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r9,%rsi,8)
    incq %rsi
    jmp .Lj_scalar
.Lj_scalar_done:
    jmp .Lj_vec_done
    
.Lj_vec_done:
    incq %rcx
    jmp .Lk_loop
    
.Lk_done:
    incq %r8
    jmp .Li_loop
    
.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size gemm, .-gemm
