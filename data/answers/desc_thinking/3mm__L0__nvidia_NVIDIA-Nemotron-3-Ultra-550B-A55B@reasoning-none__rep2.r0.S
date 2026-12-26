# x86-64 assembly implementation of mm3
# Computes G = (A*B) * (C*D) using temporary matrices E (A*B) and F (C*D)
# All matrices in row-major layout
# Uses AVX2 (256-bit vectors, 4 doubles per vector)

.section .text
.align 16
.globl mm3
.type mm3, @function

mm3:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Load arguments
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r9 = E (ni x nj), [rsp+48] = A (ni x nk), [rsp+56] = B (nk x nj)
    # [rsp+64] = F (nj x nl), [rsp+72] = C (nj x nm), [rsp+80] = D (nm x nl), [rsp+88] = G (ni x nl)
    
    movq    %rdi, %r15        # r15 = ni
    movq    %rsi, %r14        # r14 = nj
    movq    %rdx, %r13        # r13 = nk
    movq    %rcx, %r12        # r12 = nl
    movq    %r8,  %r11        # r11 = nm
    movq    %r9,  %rbx        # rbx = E
    movq    48(%rsp), %rax    # rax = A
    movq    56(%rsp), %rbp    # rbp = B
    movq    64(%rsp), %r8     # r8 = F
    movq    72(%rsp), %r9     # r9 = C
    movq    80(%rsp), %r10    # r10 = D
    movq    88(%rsp), %rdi    # rdi = G (reuse for output)
    
    ############################################################
    # Step 1: Compute E = A * B (ni x nj) = (ni x nk) * (nk x nj)
    ############################################################
    
    # We'll compute row by row of E
    # For each row i of A, compute full row i of E
    xorq    %rax, %rax        # i = 0
.L_outer_i_E:
    cmpq    %r15, %rax
    jge     .L_done_E
    
    # Base pointers for this row
    leaq    (%rbx,%rax,8), %rdx    # E + i*nj (will multiply by nj below)
    imulq   %r14, %rax             # i * nj
    leaq    (%rbx,%rax,8), %rdx    # rdx = E + i*nj*8 (row i of E)
    
    # A row pointer: A + i*nk
    movq    48(%rsp), %rsi         # A
    movq    %rax, %rcx
    imulq   %r13, %rcx             # i * nk
    leaq    (%rsi,%rcx,8), %rsi    # rsi = A + i*nk*8
    
    # For each column j of E, we compute dot product of A[i,:] and B[:,j]
    # We'll process j in chunks of 4 (AVX2)
    xorq    %rcx, %rcx            # j = 0
.L_inner_j_E:
    cmpq    %r14, %rcx
    jge     .L_next_i_E
    
    # Check if we have at least 4 columns left
    leaq    3(%rcx), %r8
    cmpq    %r14, %r8
    jl      .L_vector_j_E
    
    # Scalar cleanup for remaining 1-3 columns
.L_scalar_j_E:
    cmpq    %r14, %rcx
    jge     .L_next_i_E
    
    # Compute E[i,j] = sum_k A[i,k] * B[k,j]
    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator = 0
    xorq    %r8, %r8               # k = 0
.L_k_loop_scalar_E:
    cmpq    %r13, %r8
    jge     .L_store_scalar_E
    
    vmovsd  (%rsi,%r8,8), %xmm1    # A[i,k]
    # B[k,j] = B + k*nj + j
    movq    %rbp, %r9              # B
    imulq   %r14, %r8              # k * nj
    leaq    (%r9,%r8,8), %r9       # B + k*nj
    vmovsd  (%r9,%rcx,8), %xmm2    # B[k,j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r8
    jmp     .L_k_loop_scalar_E
.L_store_scalar_E:
    vmovsd  %xmm0, (%rdx,%rcx,8)   # E[i,j] = accumulator
    incq    %rcx
    jmp     .L_scalar_j_E
    
.L_vector_j_E:
    # Vectorized computation for 4 columns at once
    # We'll accumulate 4 dot products simultaneously
    vxorpd  %ymm0, %ymm0, %ymm0    # acc0-3 for j, j+1, j+2, j+3
    
    xorq    %r8, %r8               # k = 0
.L_k_loop_vec_E:
    cmpq    %r13, %r8
    jge     .L_store_vec_E
    
    # Load A[i,k] and broadcast to 4 lanes
    vmovsd  (%rsi,%r8,8), %xmm1
    vbroadcastsd %xmm1, %ymm1      # ymm1 = [A[i,k], A[i,k], A[i,k], A[i,k]]
    
    # Load B[k, j:j+4] - contiguous in memory since row-major
    movq    %rbp, %r9              # B
    imulq   %r14, %r8              # k * nj
    leaq    (%r9,%r8,8), %r9       # B + k*nj
    vmovupd (%r9,%rcx,8), %ymm2    # B[k, j..j+3]
    
    # Multiply and accumulate
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    incq    %r8
    jmp     .L_k_loop_vec_E
.L_store_vec_E:
    vmovupd %ymm0, (%rdx,%rcx,8)   # Store 4 results
    addq    $4, %rcx
    jmp     .L_inner_j_E
    
.L_next_i_E:
    # Restore i and increment
    movq    %rax, %rcx
    movq    %r15, %rax             # ni
    # Actually we need to track i separately
    # Let's restructure: use a dedicated counter
    jmp     .L_outer_i_E_done
    
# Need to restructure loop counters
.L_outer_i_E_done:
    # This approach is messy. Let's restart with cleaner register allocation.

# ============================================================
# RESTART WITH CLEANER REGISTER ALLOCATION
# ============================================================

# Let me redesign with fixed register assignment:
# r15 = ni, r14 = nj, r13 = nk, r12 = nl, r11 = nm
# rbx = E, rbp = A, r8 = B, r9 = F, r10 = C, r11 = D, rdi = G
# Use rsi, rdx, rcx, rax, r8-r11 as temporaries

# Actually, let me just write the complete optimized version properly.

# We'll use the following strategy:
# 1. Compute E = A*B using blocked/optimized kernel
# 2. Compute F = C*D using similar kernel  
# 3. Compute G = E*F using similar kernel

# For each multiplication, we'll use a microkernel that computes 4x4 or 4xN blocks

# Given the complexity, let me write a clean version with proper loop structure

.section .text
.align 16
.globl mm3
.type mm3, @function

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Arguments
    movq    %rdi, %r15        # ni
    movq    %rsi, %r14        # nj
    movq    %rdx, %r13        # nk
    movq    %rcx, %r12        # nl
    movq    %r8,  %r11        # nm
    movq    %r9,  %rbx        # E
    movq    48(%rsp), %rax    # A
    movq    56(%rsp), %rbp    # B
    movq    64(%rsp), %r8     # F
    movq    72(%rsp), %r9     # C
    movq    80(%rsp), %r10    # D
    movq    88(%rsp), %rdi    # G
    
    # Save base pointers
    movq    %rax, 0(%rsp)     # Save A
    movq    %rbp, 8(%rsp)     # Save B
    movq    %r8, 16(%rsp)     # Save F
    movq    %r9, 24(%rsp)     # Save C
    movq    %r10, 32(%rsp)    # Save D
    movq    %rdi, 40(%rsp)    # Save G
    
    ############################################################
    # Step 1: E = A * B  (ni x nj) = (ni x nk) * (nk x nj)
    ############################################################
    
    # Zero E matrix (ni * nj elements)
    movq    %r15, %rax
    imulq   %r14, %rax        # ni * nj
    testq   %rax, %rax
    jz      .L_done_zero_E
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbx, %rdi
    xorq    %rcx, %rcx
.L_zero_E_vec:
    leaq    3(%rcx), %rdx
    cmpq    %rax, %rdx
    jl      .L_zero_E_vec_body
    jmp     .L_zero_E_scalar
.L_zero_E_vec_body:
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .L_zero_E_vec
.L_zero_E_scalar:
    cmpq    %rax, %rcx
    jge     .L_done_zero_E
    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .L_zero_E_scalar
.L_done_zero_E:
    
    # Compute E[i,j] += A[i,k] * B[k,j]
    # Loop order: k outer, i middle, j inner (for better cache)
    # But we'll use i outer, j inner with k reduction for simplicity with vectorization
    
    xorq    %rax, %rax        # i = 0
.L_E_i_loop:
    cmpq    %r15, %rax
    jge     .L_E_i_done
    
    # E row base: E + i * nj
    movq    %rax, %rcx
    imulq   %r14, %rcx        # i * nj
    leaq    (%rbx,%rcx,8), %rdx   # rdx = E[i,:]
    
    # A row base: A + i * nk
    movq    0(%rsp), %rsi     # A
    movq    %rax, %rcx
    imulq   %r13, %rcx        # i * nk
    leaq    (%rsi,%rcx,8), %rsi   # rsi = A[i,:]
    
    xorq    %rcx, %rcx        # j = 0
.L_E_j_loop:
    cmpq    %r14, %rcx
    jge     .L_E_next_i
    
    # Process 4 columns at a time
    leaq    3(%rcx), %r8
    cmpq    %r14, %r8
    jl      .L_E_j_vec
    
    # Scalar for remainder
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r8, %r8          # k = 0
.L_E_k_scalar:
    cmpq    %r13, %r8
    jge     .L_E_store_scalar
    vmovsd  (%rsi,%r8,8), %xmm1        # A[i,k]
    # B[k, j] = B + k*nj + j
    movq    8(%rsp), %r9      # B
    movq    %r8, %r10
    imulq   %r14, %r10        # k * nj
    leaq    (%r9,%r10,8), %r9
    vmovsd  (%r9,%rcx,8), %xmm2        # B[k,j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r8
    jmp     .L_E_k_scalar
.L_E_store_scalar:
    vmovsd  %xmm0, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .L_E_j_loop
    
.L_E_j_vec:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r8, %r8          # k = 0
.L_E_k_vec:
    cmpq    %r13, %r8
    jge     .L_E_store_vec
    vmovsd  (%rsi,%r8,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    movq    8(%rsp), %r9      # B
    movq    %r8, %r10
    imulq   %r14, %r10        # k * nj
    leaq    (%r9,%r10,8), %r9
    vmovupd (%r9,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    incq    %r8
    jmp     .L_E_k_vec
.L_E_store_vec:
    vmovupd %ymm0, (%rdx,%rcx,8)
    addq    $4, %rcx
    jmp     .L_E_j_loop
    
.L_E_next_i:
    incq    %rax
    jmp     .L_E_i_loop
.L_E_i_done:
    
    ############################################################
    # Step 2: F = C * D  (nj x nl) = (nj x nm) * (nm x nl)
    ############################################################
    
    # Zero F matrix (nj * nl elements)
    movq    %r14, %rax
    imulq   %r12, %rax        # nj * nl
    testq   %rax, %rax
    jz      .L_done_zero_F
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    16(%rsp), %rdi    # F
    xorq    %rcx, %rcx
.L_zero_F_vec:
    leaq    3(%rcx), %rdx
    cmpq    %rax, %rdx
    jl      .L_zero_F_vec_body
    jmp     .L_zero_F_scalar
.L_zero_F_vec_body:
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .L_zero_F_vec
.L_zero_F_scalar:
    cmpq    %rax, %rcx
    jge     .L_done_zero_F
    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .L_zero_F_scalar
.L_done_zero_F:
    
    # Compute F[i,j] += C[i,k] * D[k,j]
    xorq    %rax, %rax        # i = 0 (row of C/F)
.L_F_i_loop:
    cmpq    %r14, %rax
    jge     .L_F_i_done
    
    # F row base: F + i * nl
    movq    %rax, %rcx
    imulq   %r12, %rcx        # i * nl
    movq    16(%rsp), %rdx    # F
    leaq    (%rdx,%rcx,8), %rdx   # rdx = F[i,:]
    
    # C row base: C + i * nm
    movq    24(%rsp), %rsi    # C
    movq    %rax, %rcx
    imulq   %r11, %rcx        # i * nm
    leaq    (%rsi,%rcx,8), %rsi   # rsi = C[i,:]
    
    xorq    %rcx, %rcx        # j = 0
.L_F_j_loop:
    cmpq    %r12, %rcx
    jge     .L_F_next_i
    
    leaq    3(%rcx), %r8
    cmpq    %r12, %r8
    jl      .L_F_j_vec
    
    # Scalar remainder
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r8, %r8          # k = 0
.L_F_k_scalar:
    cmpq    %r11, %r8
    jge     .L_F_store_scalar
    vmovsd  (%rsi,%r8,8), %xmm1        # C[i,k]
    movq    32(%rsp), %r9      # D
    movq    %r8, %r10
    imulq   %r12, %r10        # k * nl
    leaq    (%r9,%r10,8), %r9
    vmovsd  (%r9,%rcx,8), %xmm2        # D[k,j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r8
    jmp     .L_F_k_scalar
.L_F_store_scalar:
    vmovsd  %xmm0, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .L_F_j_loop
    
.L_F_j_vec:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r8, %r8          # k = 0
.L_F_k_vec:
    cmpq    %r11, %r8
    jge     .L_F_store_vec
    vmovsd  (%rsi,%r8,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    movq    32(%rsp), %r9      # D
    movq    %r8, %r10
    imulq   %r12, %r10        # k * nl
    leaq    (%r9,%r10,8), %r9
    vmovupd (%r9,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    incq    %r8
    jmp     .L_F_k_vec
.L_F_store_vec:
    vmovupd %ymm0, (%rdx,%rcx,8)
    addq    $4, %rcx
    jmp     .L_F_j_loop
    
.L_F_next_i:
    incq    %rax
    jmp     .L_F_i_loop
.L_F_i_done:
    
    ############################################################
    # Step 3: G = E * F  (ni x nl) = (ni x nj) * (nj x nl)
    ############################################################
    
    # Zero G matrix (ni * nl elements)
    movq    %r15, %rax
    imulq   %r12, %rax        # ni * nl
    testq   %rax, %rax
    jz      .L_done_zero_G
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    40(%rsp), %rdi    # G
    xorq    %rcx, %rcx
.L_zero_G_vec:
    leaq    3(%rcx), %rdx
    cmpq    %rax, %rdx
    jl      .L_zero_G_vec_body
    jmp     .L_zero_G_scalar
.L_zero_G_vec_body:
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .L_zero_G_vec
.L_zero_G_scalar:
    cmpq    %rax, %rcx
    jge     .L_done_zero_G
    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .L_zero_G_scalar
.L_done_zero_G:
    
    # Compute G[i,j] += E[i,k] * F[k,j]
    xorq    %rax, %rax        # i = 0
.L_G_i_loop:
    cmpq    %r15, %rax
    jge     .L_G_i_done
    
    # G row base: G + i * nl
    movq    %rax, %rcx
    imulq   %r12, %rcx        # i * nl
    movq    40(%rsp), %rdx    # G
    leaq    (%rdx,%rcx,8), %rdx   # rdx = G[i,:]
    
    # E row base: E + i * nj
    movq    %rbx, %rsi        # E
    movq    %rax, %rcx
    imulq   %r14, %rcx        # i * nj
    leaq    (%rsi,%rcx,8), %rsi   # rsi = E[i,:]
    
    xorq    %rcx, %rcx        # j = 0
.L_G_j_loop:
    cmpq    %r12, %rcx
    jge     .L_G_next_i
    
    leaq    3(%rcx), %r8
    cmpq    %r12, %r8
    jl      .L_G_j_vec
    
    # Scalar remainder
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r8, %r8          # k = 0
.L_G_k_scalar:
    cmpq    %r14, %r8
    jge     .L_G_store_scalar
    vmovsd  (%rsi,%r8,8), %xmm1        # E[i,k]
    movq    16(%rsp), %r9      # F
    movq    %r8, %r10
    imulq   %r12, %r10        # k * nl
    leaq    (%r9,%r10,8), %r9
    vmovsd  (%r9,%rcx,8), %xmm2        # F[k,j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r8
    jmp     .L_G_k_scalar
.L_G_store_scalar:
    vmovsd  %xmm0, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .L_G_j_loop
    
.L_G_j_vec:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r8, %r8          # k = 0
.L_G_k_vec:
    cmpq    %r14, %r8
    jge     .L_G_store_vec
    vmovsd  (%rsi,%r8,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    movq    16(%rsp), %r9      # F
    movq    %r8, %r10
    imulq   %r12, %r10        # k * nl
    leaq    (%r9,%r10,8), %r9
    vmovupd (%r9,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    incq    %r8
    jmp     .L_G_k_vec
.L_G_store_vec:
    vmovupd %ymm0, (%rdx,%rcx,8)
    addq    $4, %rcx
    jmp     .L_G_j_loop
    
.L_G_next_i:
    incq    %rax
    jmp     .L_G_i_loop
.L_G_i_done:
    
    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
