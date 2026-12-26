.globl mm2
.text

mm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # After 5 pushes, stack layout:
    # [rsp] = r15, [rsp+8] = r14, [rsp+16] = r13
    # [rsp+24] = r12, [rsp+32] = rbx
    # [rsp+40] = return address
    # [rsp+48] = B, [rsp+56] = C, [rsp+64] = D
    
    # Load stack arguments
    movq 48(%rsp), %r10      # r10 = B
    movq 56(%rsp), %r11      # r11 = C
    movq 64(%rsp), %r9       # r9 = D
    
    # Save loop bounds in callee-saved registers
    movq %rdi, %rbx          # rbx = ni
    movq %rsi, %r12          # r12 = nj
    movq %rdx, %r13          # r13 = nk
    movq %rcx, %r14          # r14 = nl
    
    # r15 = tmp pointer
    movq %r8, %r15
    
    # ============================
    # Phase 1: Initialize tmp to 0
    # ============================
    # for i = 0 to ni-1
    xorq %rax, %rax          # i = 0
init_i_loop:
    cmpq %rbx, %rax
    jge init_done
    
    # for j = 0 to nj-1
    xorq %rcx, %rcx          # j = 0
init_j_loop:
    cmpq %r12, %rcx
    jge init_next_i
    
    # tmp[i*nj + j] = 0
    movq %rax, %rdx
    imulq %r12, %rdx         # i*nj
    addq %rcx, %rdx          # + j
    leaq (%r15,%rdx,8), %rdi # tmp + (i*nj+j)*8
    
    # Vectorized if possible (4 doubles)
    leaq 4(%rcx), %rdx
    cmpq %r12, %rdx
    jg init_scalar
    
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq $4, %rcx
    jmp init_j_loop
    
init_scalar:
    vxorpd %xmm0, %xmm0, %xmm0
    movsd %xmm0, (%rdi)
    incq %rcx
    jmp init_j_loop
    
init_next_i:
    incq %rax
    jmp init_i_loop
init_done:

    # ============================
    # Phase 2: tmp = alpha * A * B
    # ============================
    vbroadcastsd %xmm0, %ymm8   # ymm8 = alpha broadcast
    
    # for i = 0 to ni-1
    xorq %rax, %rax          # i = 0
p1_i_loop:
    cmpq %rbx, %rax
    jge p1_done
    
    # for k = 0 to nk-1
    xorq %rdx, %rdx          # k = 0
p1_k_loop:
    cmpq %r13, %rdx
    jge p1_next_i
    
    # Load A[i][k] and compute factor = alpha * A[i][k]
    movq %rax, %rdi
    imulq %r13, %rdi         # i*nk
    addq %rdx, %rdi          # + k
    leaq (%r9,%rdi,8), %rsi  # A + (i*nk+k)*8
    vmovsd (%rsi), %xmm0     # load A[i][k]
    vbroadcastsd %xmm0, %ymm9 # broadcast A[i][k]
    vmulpd %ymm8, %ymm9, %ymm9 # ymm9 = alpha * A[i][k] broadcast
    
    # B_row_ptr = B + k*nj*8
    movq %rdx, %rdi
    imulq %r12, %rdi         # k*nj
    leaq (%r10,%rdi,8), %rsi # B + k*nj*8
    
    # for j = 0 to nj-1
    xorq %rcx, %rcx          # j = 0
p1_j_loop:
    cmpq %r12, %rcx
    jge p1_next_k
    
    # tmp_ptr = tmp + (i*nj + j)*8
    movq %rax, %rdi
    imulq %r12, %rdi         # i*nj
    addq %rcx, %rdi          # + j
    leaq (%r15,%rdi,8), %r8  # tmp + (i*nj+j)*8
    
    # Check if we can do 4 at once
    leaq 4(%rcx), %rdi
    cmpq %r12, %rdi
    jg p1_scalar
    
    # Vectorized: process 4 j's
    vmovupd (%rsi,%rcx,8), %ymm0    # load B[k][j..j+3]
    vmulpd %ymm9, %ymm0, %ymm0      # multiply by factor
    vmovupd (%r8), %ymm1            # load tmp[i][j..j+3]
    vaddpd %ymm0, %ymm1, %ymm1      # add
    vmovupd %ymm1, (%r8)            # store back
    
    addq $4, %rcx
    jmp p1_j_loop
    
p1_scalar:
    # Scalar: process 1 j
    vmovsd (%rsi,%rcx,8), %xmm0    # load B[k][j]
    vmulpd %xmm9, %xmm0, %xmm0     # multiply by factor
    vmovsd (%r8), %xmm1            # load tmp[i][j]
    vaddpd %xmm0, %xmm1, %xmm1     # add
    vmovsd %xmm1, (%r8)            # store back
    
    incq %rcx
    jmp p1_j_loop
    
p1_next_k:
    incq %rdx
    jmp p1_k_loop
    
p1_next_i:
    incq %rax
    jmp p1_i_loop
p1_done:

    # ============================
    # Phase 3: D = beta * D + tmp * C
    # ============================
    vbroadcastsd %xmm1, %ymm8   # ymm8 = beta broadcast
    
    # for i = 0 to ni-1
    xorq %rax, %rax          # i = 0
p2_i_loop:
    cmpq %rbx, %rax
    jge p2_done
    
    # for j = 0 to nl-1
    xorq %rcx, %rcx          # j = 0
p2_j_loop:
    cmpq %r14, %rcx
    jge p2_next_i
    
    # D_ptr = D + (i*nl + j)*8
    movq %rax, %rdx
    imulq %r14, %rdx         # i*nl
    addq %rcx, %rdx          # + j
    leaq (%r9,%rdx,8), %rsi  # D + (i*nl+j)*8
    
    # Check if we can do 4 at once
    leaq 4(%rcx), %rdx
    cmpq %r14, %rdx
    jg p2_scalar
    
    # Vectorized: process 4 j's
    vmovupd (%rsi), %ymm0    # load D[i][j..j+3]
    vmulpd %ymm8, %ymm0, %ymm0  # multiply by beta
    
    # for k = 0 to nj-1
    xorq %rdi, %rdi          # k = 0
p2_k_vec:
    cmpq %r12, %rdi
    jge p2_store_vec
    
    # tmp[i][k] scalar
    movq %rax, %rdx
    imulq %r12, %rdx         # i*nj
    addq %rdi, %rdx          # + k
    movq (%r15,%rdx,8), %xmm1 # load tmp[i][k]
    vbroadcastsd %xmm1, %ymm1 # broadcast
    
    # C[k][j..j+3]
    movq %rdi, %rdx
    imulq %r14, %rdx         # k*nl
    addq %rcx, %rdx          # + j
    leaq (%r11,%rdx,8), %r8  # C + (k*nl+j)*8
    vmovupd (%r8), %ymm2     # load C[k][j..j+3]
    
    vmulpd %ymm1, %ymm2, %ymm2 # tmp[i][k] * C[k][j..j+3]
    vaddpd %ymm2, %ymm0, %ymm0 # accumulate
    
    incq %rdi
    jmp p2_k_vec
    
p2_store_vec:
    vmovupd %ymm0, (%rsi)    # store D[i][j..j+3]
    addq $4, %rcx
    jmp p2_j_loop
    
p2_scalar:
    # Scalar: process 1 j
    vmovsd (%rsi), %xmm0     # load D[i][j]
    vmulsd %xmm1, %xmm0, %xmm0 # multiply by beta
    
    # for k = 0 to nj-1
    xorq %rdi, %rdi          # k = 0
p2_k_scalar:
    cmpq %r12, %rdi
    jge p2_store_scalar
    
    # tmp[i][k] scalar
    movq %rax, %rdx
    imulq %r12, %rdx         # i*nj
    addq %rdi, %rdx          # + k
    vmovsd (%r15,%rdx,8), %xmm2 # load tmp[i][k]
    
    # C[k][j] scalar
    movq %rdi, %rdx
    imulq %r14, %rdx         # k*nl
    addq %rcx, %rdx          # + j
    vmovsd (%r11,%rdx,8), %xmm3 # load C[k][j]
    
    vmulsd %xmm2, %xmm3, %xmm3 # tmp[i][k] * C[k][j]
    vaddsd %xmm3, %xmm0, %xmm0 # accumulate
    
    incq %rdi
    jmp p2_k_scalar
    
p2_store_scalar:
    vmovsd %xmm0, (%rsi)     # store D[i][j]
    incq %rcx
    jmp p2_j_loop
    
p2_next_i:
    incq %rax
    jmp p2_i_loop
p2_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
