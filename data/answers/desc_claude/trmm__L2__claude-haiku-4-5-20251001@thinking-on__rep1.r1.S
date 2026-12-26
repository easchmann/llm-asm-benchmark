.globl trmm
.align 16
trmm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    # Compute B = alpha * A^T * B
    # where A is unit lower triangular (diagonal = 1, only lower part stored)
    
    xorq %rax, %rax        # i = 0
    
.L_i_loop:
    cmpq %rdi, %rax
    jge .L_i_done
    
    # Compute base address for row i of B: rcx + i*n*8
    movq %rax, %r10
    imulq %rsi, %r10
    shlq $3, %r10
    addq %rcx, %r10
    
    # First: multiply B[i,j] by alpha for all j
    xorq %r8, %r8          # j = 0
    
    # Prepare alpha as a vector for AVX operations
    vbroadcastsd %xmm0, %ymm5
    
.L_j1_loop:
    # Check if we can do 4-element AVX operation
    movq %rsi, %r9
    subq %r8, %r9          # remaining columns
    cmpq $4, %r9
    jl .L_j1_scalar
    
    # Process 4 columns with AVX
    vmovupd (%r10, %r8, 8), %ymm1
    vmulpd %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, (%r10, %r8, 8)
    
    addq $4, %r8
    jmp .L_j1_loop
    
.L_j1_scalar:
    cmpq %rsi, %r8
    jge .L_j1_done
    
    # Process remaining columns with scalar operations
    movsd (%r10, %r8, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r10, %r8, 8)
    
    incq %r8
    jmp .L_j1_scalar
    
.L_j1_done:
    
    # Second: add contributions from rows k > i
    leaq 1(%rax), %r11  # k = i+1
    
.L_k_loop:
    cmpq %rdi, %r11
    jge .L_k_done
    
    # Get A[k,i] at offset: rdx + (k*m + i)*8
    movq %r11, %r9
    imulq %rdi, %r9
    addq %rax, %r9
    movsd (%rdx, %r9, 8), %xmm1
    mulsd %xmm0, %xmm1    # xmm1 = alpha * A[k,i]
    
    # Compute base address for row k of B: rcx + k*n*8
    movq %r11, %r9
    imulq %rsi, %r9
    shlq $3, %r9
    addq %rcx, %r9
    
    # Prepare factor as a vector
    vbroadcastsd %xmm1, %ymm6
    
    # Add factor * B[k,j] to B[i,j] for all j
    xorq %r8, %r8
    
.L_j2_loop:
    # Check if we can do 4-element AVX operation
    movq %rsi, %r12
    subq %r8, %r12         # remaining columns
    cmpq $4, %r12
    jl .L_j2_scalar
    
    # Process 4 columns with AVX
    vmovupd (%r9, %r8, 8), %ymm2
    vmovupd (%r10, %r8, 8), %ymm3
    vmulpd %ymm6, %ymm2, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r10, %r8, 8)
    
    addq $4, %r8
    jmp .L_j2_loop
    
.L_j2_scalar:
    cmpq %rsi, %r8
    jge .L_j2_done
    
    # Process remaining columns with scalar operations
    movsd (%r9, %r8, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r10, %r8, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r10, %r8, 8)
    
    incq %r8
    jmp .L_j2_scalar
    
.L_j2_done:
    
    incq %r11
    jmp .L_k_loop
    
.L_k_done:
    
    incq %rax
    jmp .L_i_loop
    
.L_i_done:
    
    popq %r12
    popq %rbp
    ret
