.globl gemm
gemm:
    # Arguments:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C
    # r8 = A
    # r9 = B
    
    push %r12
    
    # Save alpha and beta
    movsd %xmm0, %xmm6      # xmm6 = alpha (scalar)
    movsd %xmm1, %xmm7      # xmm7 = beta (scalar)
    
    # Broadcast for SIMD operations
    vbroadcastsd %xmm6, %ymm0  # ymm0 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm7, %ymm1  # ymm1 = [beta, beta, beta, beta]
    
    xor %r10, %r10          # i = 0
    
.L_i_loop:
    cmp %r10, %rdi          # if i >= ni
    jge .L_i_done
    
    xor %r11, %r11          # j = 0
    
.L_j_loop:
    cmp %r11, %rsi          # if j >= nj
    jge .L_j_next_i
    
    # Check if we can process 4 doubles at once
    mov %rsi, %r12
    sub %r11, %r12          # r12 = nj - j (remaining columns)
    cmp $4, %r12            # if remaining < 4
    jl .L_j_scalar
    
    # Process 4 j values at once using SIMD
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax          # rax = i*nj + j
    
    # Load and scale C[i][j:j+4] by beta
    vmovupd (%rcx, %rax, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    
    # Initialize accumulator
    vxorpd %ymm3, %ymm3, %ymm3
    
    # Inner loop: sum A[i][k] * B[k][j:j+4]
    xor %r12, %r12          # k = 0
    
.L_k_loop_vector:
    cmp %r12, %rdx          # if k >= nk
    jge .L_k_done_vector
    
    # Load A[i][k] and broadcast to all 4 lanes
    mov %r10, %rax
    imul %rdx, %rax
    add %r12, %rax
    vbroadcastsd (%r8, %rax, 8), %ymm4
    
    # Load B[k][j:j+4]
    mov %r12, %rax
    imul %rsi, %rax
    add %r11, %rax
    vmovupd (%r9, %rax, 8), %ymm5
    
    # Multiply and accumulate: ymm3 += ymm4 * ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3
    
    inc %r12
    jmp .L_k_loop_vector
    
.L_k_done_vector:
    # Scale accumulator by alpha and add to C
    vmulpd %ymm0, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    
    # Store result back to C[i][j:j+4]
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    vmovupd %ymm2, (%rcx, %rax, 8)
    
    add $4, %r11
    jmp .L_j_loop
    
.L_j_scalar:
    # Scalar implementation for remaining elements
    cmp %r11, %rsi          # if j >= nj
    jge .L_j_next_i
    
    # Calculate index: C[i*nj + j]
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    
    # Load C[i][j] and scale by beta
    movsd (%rcx, %rax, 8), %xmm2
    mulsd %xmm7, %xmm2
    
    # Inner loop: sum A[i][k] * B[k][j]
    xor %r12, %r12          # k = 0
    xorpd %xmm3, %xmm3      # accumulator = 0.0
    
.L_k_loop_scalar:
    cmp %r12, %rdx          # if k >= nk
    jge .L_k_done_scalar
    
    # Load A[i][k]
    mov %r10, %rax
    imul %rdx, %rax
    add %r12, %rax
    movsd (%r8, %rax, 8), %xmm4
    
    # Load B[k][j]
    mov %r12, %rax
    imul %rsi, %rax
    add %r11, %rax
    movsd (%r9, %rax, 8), %xmm5
    
    # Multiply and accumulate
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %r12
    jmp .L_k_loop_scalar
    
.L_k_done_scalar:
    # Scale accumulator by alpha and add to C[i][j]
    mulsd %xmm6, %xmm3
    addsd %xmm3, %xmm2
    
    # Store result back to C[i][j]
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    movsd %xmm2, (%rcx, %rax, 8)
    
    inc %r11
    jmp .L_j_scalar
    
.L_j_next_i:
    inc %r10
    jmp .L_i_loop
    
.L_i_done:
    pop %r12
    ret
