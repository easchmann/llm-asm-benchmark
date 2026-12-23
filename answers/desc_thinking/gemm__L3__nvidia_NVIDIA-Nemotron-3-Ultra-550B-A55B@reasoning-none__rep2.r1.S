.globl gemm
.type gemm, @function
.text
.align 32
gemm:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Move arguments to callee-saved registers
    # rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # C
    movq %r8, %rbx     # A
    movq %r9, %rbp     # B
    
    # Stack space for alpha, beta (16 bytes) + alignment
    subq $32, %rsp
    vmovsd %xmm0, (%rsp)        # alpha
    vmovsd %xmm1, 8(%rsp)       # beta
    vbroadcastsd (%rsp), %ymm4      # ymm4 = [alpha, alpha, alpha, alpha]
    vbroadcastsd 8(%rsp), %ymm5     # ymm5 = [beta, beta, beta, beta]
    
    # Precompute row strides in bytes
    # C and B have row stride = nj * 8
    leaq (,%r13,8), %rax
    movq %rax, %r10             # r10 = row_stride_C = row_stride_B = nj*8
    # A has row stride = nk * 8
    leaq (,%r14,8), %rax
    movq %rax, %r11             # r11 = row_stride_A = nk*8
    
    # Outer loop over i (rows of A and C)
    xorq %rdi, %rdi             # i = 0
.align 32
.L_i_loop:
    # Compute base address of C row i: C + i * row_stride_C
    movq %r15, %rax
    imulq %r10, %rdi, %rax      # %rax = C_row_i
    # Compute base address of A row i: A + i * row_stride_A
    movq %rbx, %rdx
    imulq %r11, %rdi, %rdx      # %rdx = A_row_i
    
    # Inner loop over j (columns of B and C) in steps of 4
    xorq %rsi, %rsi             # j = 0
    cmpq $4, %r13
    jl .L_j_scalar_loop         # if nj < 4, go to scalar loop
    
.align 32
.L_j_vec_loop:
    # Check if we have at least 4 columns left
    leaq 4(%rsi), %rcx
    cmpq %r13, %rcx
    jg .L_j_scalar_loop
    
    # Load C[i, j:j+3] (4 doubles)
    vmovupd (%rax,%rsi,8), %ymm0
    
    # Scale C by beta: C = beta * C
    vmulpd %ymm5, %ymm0, %ymm0
    
    # Accumulator for alpha * A * B (init to 0)
    vxorpd %ymm1, %ymm1, %ymm1
    
    # Set up pointer for B column block j: B + j*8 (for row 0)
    leaq (%rbp,%rsi,8), %r8     # %r8 = B_col_block_j (base for k=0)
    
    # Loop over k (0 to nk-1)
    xorq %rcx, %rcx             # k = 0
    # Use %r9 as running pointer for B row k, column block j
    movq %r8, %r9               # %r9 = B_kj_ptr = B + k*row_stride_B + j*8
    
.align 16
.L_k_vec_loop:
    # Load A[i,k] (scalar) and broadcast to ymm2
    vmovsd (%rdx,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    
    # Load B[k, j:j+3] from %r9
    vmovupd (%r9), %ymm3
    
    # Multiply: ymm2 (Aik) * ymm3 (Bkj) -> ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    
    # Scale by alpha: ymm3 = alpha * (Aik * Bkj)
    vmulpd %ymm4, %ymm3, %ymm3
    
    # Accumulate: ymm1 += ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    
    # Advance B pointer to next row: add row_stride_B (r10)
    addq %r10, %r9
    
    incq %rcx
    cmpq %r14, %rcx
    jl .L_k_vec_loop
    
    # Add accumulated alpha*A*B to beta*C (in ymm0)
    vaddpd %ymm1, %ymm0, %ymm0
    
    # Store result to C[i, j:j+3]
    vmovupd %ymm0, (%rax,%rsi,8)
    
    # Next j block
    addq $4, %rsi
    jmp .L_j_vec_loop
    
# Scalar loop for remaining columns (nj % 4 != 0 or nj < 4)
.align 16
.L_j_scalar_loop:
    cmpq %r13, %rsi
    jge .L_i_loop_end
    
    # Load C[i, j] (scalar)
    vmovsd (%rax,%rsi,8), %xmm0
    
    # C = beta * C
    vmulsd %xmm1, %xmm0, %xmm0
    
    # Accumulator
    vxorpd %xmm2, %xmm2, %xmm2
    
    # B column base for this j: B + j*8
    leaq (%rbp,%rsi,8), %r8
    movq %r8, %r9               # B_kj_ptr
    
    # k loop scalar
    xorq %rcx, %rcx
.align 16
.L_k_scalar_loop:
    # Load A[i,k]
    vmovsd (%rdx,%rcx,8), %xmm3
    
    # Load B[k,j]
    vmovsd (%r9), %xmm4
    
    # Multiply and scale by alpha: alpha * Aik * Bkj
    vmulsd %xmm3, %xmm4, %xmm4
    vmulsd (%rsp), %xmm4, %xmm4     # alpha at (%rsp)
    
    # Accumulate
    vaddsd %xmm4, %xmm2, %xmm2
    
    # Next B row
    addq %r10, %r9
    
    incq %rcx
    cmpq %r14, %rcx
    jl .L_k_scalar_loop
    
    # Add to C
    vaddsd %xmm2, %xmm0, %xmm0
    
    # Store
    vmovsd %xmm0, (%rax,%rsi,8)
    
    incq %rsi
    jmp .L_j_scalar_loop
    
.align 16
.L_i_loop_end:
    incq %rdi
    cmpq %r12, %rdi
    jl .L_i_loop
    
    # Epilogue
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
