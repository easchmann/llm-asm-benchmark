.text
.globl bicg

bicg:
    # Save r12 (callee-saved register)
    pushq %r12
    
    # Arguments:
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = s
    # %r8 = q
    # %r9 = p
    # 16(%rsp) = r (after the push)
    
    movq 16(%rsp), %r10  # r
    
    # Initialize s array to 0.0
    pxor %xmm0, %xmm0
    
    xorq %rax, %rax
init_s_loop:
    movsd %xmm0, (%rcx, %rax, 8)
    addq $1, %rax
    cmpq %rdi, %rax
    jl init_s_loop
    
    # Iterate over rows i from 0 to n-1
    xorq %r11, %r11
    
row_loop:
    # Load r[i]
    movsd (%r10, %r11, 8), %xmm2
    
    # Initialize q[i] accumulator
    pxor %xmm1, %xmm1
    
    # For j from 0 to m-1
    xorq %rax, %rax
    
col_loop:
    # Compute index i*m + j for A
    movq %r11, %r12
    imulq %rdi, %r12
    addq %rax, %r12
    
    # Load A[i*m + j]
    movsd (%rdx, %r12, 8), %xmm3
    
    # s[j] += r[i] * A[i*m + j]
    movsd (%rcx, %rax, 8), %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%rcx, %rax, 8)
    
    # q[i] += A[i*m + j] * p[j]
    movsd %xmm3, %xmm5
    movsd (%r9, %rax, 8), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm1
    
    addq $1, %rax
    cmpq %rdi, %rax
    jl col_loop
    
    # Store q[i]
    movsd %xmm1, (%r8, %r11, 8)
    
    addq $1, %r11
    cmpq %rsi, %r11
    jl row_loop
    
    popq %r12
    ret
