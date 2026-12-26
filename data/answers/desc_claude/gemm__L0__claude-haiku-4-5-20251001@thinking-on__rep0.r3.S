.globl gemm

gemm:
    pushq %rbx
    pushq %r12
    
    xorq %r10, %r10            # i = 0
    
.Li_loop:
    cmpq %rdi, %r10            # compare i with ni
    jge .Ldone                 # jump if i >= ni
    
    # Compute C_offset = i * nj (element index, not byte offset)
    movq %r10, %rbx
    imulq %rsi, %rbx
    
    # Phase 1: Scale C[i, j] by beta for all j
    xorq %r11, %r11            # j = 0
    
.Lscale_j:
    cmpq %rsi, %r11            # compare j with nj
    jge .Lk_init               # jump if j >= nj
    
    # Calculate index = i*nj + j
    movq %rbx, %rax
    addq %r11, %rax
    
    # C[index] *= beta
    movsd (%rcx,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rcx,%rax,8)
    
    incq %r11
    jmp .Lscale_j
    
.Lk_init:
    xorq %r12, %r12            # k = 0
    
.Lk_loop:
    cmpq %rdx, %r12            # compare k with nk
    jge .Li_next               # jump if k >= nk
    
    # Load A[i*nk + k] and pre-multiply by alpha
    movq %r10, %rax
    imulq %rdx, %rax
    addq %r12, %rax
    
    movsd (%r8,%rax,8), %xmm2
    mulsd %xmm0, %xmm2        # xmm2 = alpha * A[i, k]
    
    # Phase 2: Update C[i, j] for all j using A[i,k] * B[k,j]
    xorq %r11, %r11            # j = 0
    
.Lj_loop:
    cmpq %rsi, %r11            # compare j with nj
    jge .Lk_next               # jump if j >= nj
    
    # Load B[k*nj + j]
    movq %r12, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    
    movsd (%r9,%rax,8), %xmm3
    
    # Compute alpha * A[i,k] * B[k,j]
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    
    # C[i*nj + j] += alpha * A[i,k] * B[k,j]
    movq %rbx, %rax
    addq %r11, %rax
    
    movsd (%rcx,%rax,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rcx,%rax,8)
    
    incq %r11
    jmp .Lj_loop
    
.Lk_next:
    incq %r12
    jmp .Lk_loop
    
.Li_next:
    incq %r10
    jmp .Li_loop
    
.Ldone:
    popq %r12
    popq %rbx
    ret
