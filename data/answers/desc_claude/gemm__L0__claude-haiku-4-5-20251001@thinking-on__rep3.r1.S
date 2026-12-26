.globl gemm
.type gemm, @function
gemm:
    # Arguments (System V AMD64 ABI):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C
    # r8 = A
    # r9 = B
    
    pushq %r12
    pushq %r13
    pushq %r14
    
    xorq %rax, %rax        # i = 0
    
.loop_i:
    cmpq %rdi, %rax        # if (i >= ni)
    jge .end
    
    # Scale row i of C by beta
    xorq %r10, %r10        # j = 0
    
.scale_loop:
    cmpq %rsi, %r10        # if (j >= nj)
    jge .scale_done
    
    movq %rax, %r11
    imulq %rsi, %r11       # r11 = i * nj
    addq %r10, %r11        # r11 = i * nj + j
    
    movsd (%rcx, %r11, 8), %xmm2   # xmm2 = C[i*nj+j]
    mulsd %xmm1, %xmm2            # xmm2 *= beta
    movsd %xmm2, (%rcx, %r11, 8)   # C[i*nj+j] = xmm2
    
    incq %r10
    jmp .scale_loop
    
.scale_done:
    # Multiply-accumulate
    xorq %r12, %r12        # k = 0
    
.k_loop:
    cmpq %rdx, %r12        # if (k >= nk)
    jge .k_done
    
    xorq %r10, %r10        # j = 0
    
.j_loop:
    cmpq %rsi, %r10        # if (j >= nj)
    jge .j_done
    
    # Compute indices
    movq %rax, %r11
    imulq %rdx, %r11       # r11 = i * nk
    addq %r12, %r11        # r11 = i * nk + k (index for A)
    
    movq %r12, %r13
    imulq %rsi, %r13       # r13 = k * nj
    addq %r10, %r13        # r13 = k * nj + j (index for B)
    
    movq %rax, %r14
    imulq %rsi, %r14       # r14 = i * nj
    addq %r10, %r14        # r14 = i * nj + j (index for C)
    
    # Load values
    movsd (%r8, %r11, 8), %xmm2    # xmm2 = A[i*nk+k]
    movsd (%r9, %r13, 8), %xmm3    # xmm3 = B[k*nj+j]
    movsd (%rcx, %r14, 8), %xmm4   # xmm4 = C[i*nj+j]
    
    # Compute: C[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]
    mulsd %xmm0, %xmm2           # xmm2 *= alpha
    mulsd %xmm3, %xmm2           # xmm2 *= B[k*nj+j]
    addsd %xmm2, %xmm4           # xmm4 += xmm2
    
    movsd %xmm4, (%rcx, %r14, 8)  # C[i*nj+j] = xmm4
    
    incq %r10
    jmp .j_loop
    
.j_done:
    incq %r12
    jmp .k_loop
    
.k_done:
    incq %rax
    jmp .loop_i
    
.end:
    popq %r14
    popq %r13
    popq %r12
    ret
