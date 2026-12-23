.text
.globl trmm
.type trmm, @function
trmm:
    # System V AMD64 ABI:
    # %rdi = m
    # %rsi = n
    # %xmm0 = alpha
    # %rcx = A
    # %r8  = B
    
    movq %rdi, %r12      # r12 = m
    movq %rsi, %r13      # r13 = n
    movapd %xmm0, %xmm12 # xmm12 = alpha
    movq %rcx, %r10      # r10 = A
    movq %r8, %r11       # r11 = B
    
    # i = 0
    xorq %rax, %rax      # rax = i
    
.loop_i:
    # rbx = i (current row)
    movq %rax, %rbx
    
    # Pointer to row i of B: B + i*n
    movq %r13, %r14      # r14 = n
    imulq %rax, %r14     # r14 = i * n
    addq %r11, %r14      # r14 = &B[i][0]
    
    # j = 0
    xorq %r15, %r15      # r15 = j
    
.loop_j:
    # &B[i][j] = r14 + j*8
    leaq (%r14, %r15, 8), %r16   # r16 = &B[i][j]
    movsd (%r16), %xmm0           # xmm0 = B[i][j] (accumulator)
    
    # k = i + 1
    leaq 1(%rbx), %rdx            # rdx = k = i + 1
    
    # If k >= m, skip the inner loop
    cmpq %r12, %rdx
    jae .end_k_loop
    
.loop_k:
    # A[k*m + i]: offset = k*m + i
    movq %r12, %r9           # r9 = m
    imulq %rdx, %r9         # r9 = k * m
    addq %rbx, %r9          # r9 = k * m + i
    addq %r10, %r9          # r9 = &A[k*m + i]
    
    # B[k*n + j]: offset = k*n + j
    movq %r13, %r8c         # wait, r8c is the lower 32 bits of r8. I need a 64-bit reg.
    # Let me use %r8 as a temp, but I saved B in r11, so r8 is free now.
    movq %r13, %r8          # r8 = n
    imulq %rdx, %r8         # r8 = k * n
    addq %r15, %r8          # r8 = k * n + j
    addq %r11, %r8          # r8 = &B[k*n + j]
    
    movsd (%r9), %xmm2      # xmm2 = A[k*m + i]
    movsd (%r8), %xmm3      # xmm3 = B[k][j]
    mulsd %xmm3, %xmm2      # xmm2 = A[k*m + i] * B[k][j]
    addsd %xmm2, %xmm0      # xmm0 += product
    
    addq $1, %rdx           # k++
    cmpq %r12, %rdx
    jl .loop_k              # if k < m, continue
    
.end_k_loop:
    # xmm0 = sum. Multiply by alpha.
    mulsd %xmm12, %xmm0     # xmm0 = alpha * sum
    
    # Store back
    movsd %xmm0, (%r16)
    
    addq $1, %r15           # j++
    cmpq %r13, %r15
    jl .loop_j              # if j < n, continue
    
    addq $1, %rax           # i++
    cmpq %r12, %rax
    jl .loop_i              # if i < m, continue
    
    ret
    
.size trmm, .-trmm
