.section .rodata
.align 32
.LCalpha: .double 1.0
.LCbeta: .double 1.0

.text
.globl syrk
.type syrk, @function
syrk:
    # RDI = n, RSI = m, XMM0 = alpha, XMM1 = beta, RDX = C, RCX = A
    
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save alpha and beta to stack
    subq $16, %rsp
    vmovsd %xmm0, 8(%rsp)     # alpha
    vmovsd %xmm1, (%rsp)      # beta
    
    # Load parameters into callee-saved registers
    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = m
    mov %rdx, %r14            # r14 = C
    mov %rcx, %r15            # r15 = A
    
    # Broadcast alpha and beta to YMM registers
    vbroadcastsd 8(%rsp), %ymm0    # ymm0 = alpha (4 copies)
    vbroadcastsd (%rsp), %ymm1     # ymm1 = beta (4 copies)
    
    # Precompute row strides in bytes
    lea (%r12, %r12, 8), %r8       # r8 = n * 8 (C row stride)
    lea (%r13, %r13, 8), %r9       # r9 = m * 8 (A row stride)
    
    # Compute aligned loop counts
    mov %r13, %rax
    shrq $2, %rax                 # m/4
    mov %rax, %rbp                # rbp = m_aligned4 (number of 4-element chunks)
    
    # Outer loop: i = 0..n-1
    xorq %rax, %rax               # rax = i
.Louter_i:
    # Compute base pointer for row i of A
    imulq %r9, %rax, %rbx         # rbx = i * m * 8
    addq %r15, %rbx               # rbx = A + i*m
    
    # Inner loop: j = 0..i
    xorq %rcx, %rcx               # rcx = j
.Linner_j:
    # Compute base pointer for row j of A
    imulq %r9, %rcx, %rdx         # rdx = j * m * 8
    addq %r15, %rdx               # rdx = A + j*m
    
    # Address of C[i][j]
    leaq (%r14, %rax, 8), %rsi
    addq %rcx, %rsi               # rsi = &C[i][j]
    
    # Load C[i][j] and multiply by beta
    vmovsd (%rsi), %xmm2
    vmulsd (%rsp), %xmm2, %xmm2   # xmm2 = beta * C[i][j]
    
    # Initialize vector accumulator to zero
    vxorpd %ymm3, %ymm3, %ymm3
    
    # Vectorized dot product loop (4 elements per iteration)
    testq %rbp, %rbp
    jz .Lscalar_k
    
    xorq %r10, %r10               # r10 = k (chunk index)
.Lvector_k:
    # Load 4 elements from A[i][k*4..k*4+3] and A[j][k*4..k*4+3]
    vmovupd (%rbx, %r10, 8), %ymm4    # A[i] chunk
    vmovupd (%rdx, %r10, 8), %ymm5    # A[j] chunk
    
    # Multiply A[i] by alpha
    vmulpd %ymm0, %ymm4, %ymm4        # ymm4 = alpha * A[i][k*4..k*4+3]
    
    # FMA: ymm3 += ymm4 * ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm3
    
    addq $4, %r10
    cmpq %rbp, %r10
    jne .Lvector_k
    
    # Horizontal sum of ymm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm3, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    
.Lscalar_k:
    # Scalar remainder loop for k = m_aligned4*4 .. m-1
    leaq (%r10, %r10, 1), %r11      # r11 = k*4
    shlq $2, %r11                   # r11 = k*4 (element index)
    
    movq %r13, %r10                 # r10 = m
.Lscalar_k_loop:
    cmpq %r10, %r11
    jae .Lstore_result
    
    vmovsd (%rbx, %r11, 8), %xmm3   # A[i][k]
    vmovsd (%rdx, %r11, 8), %xmm4   # A[j][k]
    
    vmulsd 8(%rsp), %xmm3, %xmm3    # alpha * A[i][k]
    vmulsd %xmm4, %xmm3, %xmm3      # alpha * A[i][k] * A[j][k]
    vaddsd %xmm3, %xmm2, %xmm2
    
    incq %r11
    jmp .Lscalar_k_loop
    
.Lstore_result:
    vmovsd %xmm2, (%rsi)            # Store result to C[i][j]
    
    incq %rcx
    cmpq %rax, %rcx
    jbe .Linner_j
    
    incq %rax
    cmpq %r12, %rax
    jne .Louter_i
    
    # Cleanup
    addq $16, %rsp
    vzeroupper
    
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size syrk, .-syrk
