.globl gemm
.type gemm, @function

gemm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments (System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B
    
    movq %rdi, %r10        # r10 = ni
    movq %rsi, %r11        # r11 = nj
    movq %rdx, %r12        # r12 = nk
    movq %rcx, %r13        # r13 = C
    movq %r8, %r14         # r14 = A
    movq %r9, %r15         # r15 = B
    
    # Broadcast beta to ymm5
    vbroadcastsd %xmm1, %ymm5
    
    # Main loop: for i in 0..ni-1
    xorq %r8, %r8          # i = 0
.loop_i:
    cmpq %r10, %r8
    jge .done
    
    # Compute offset for row i (in elements): row_offset = i * nj
    movq %r8, %rax
    imulq %r11, %rax       # rax = i * nj
    
    # Compute base address for C[i][:]
    leaq (%r13,%rax,8), %rbx  # rbx = C + i*nj*8
    
    # Step 1: Scale C[i][:] by beta
    xorq %rcx, %rcx        # j = 0
.scale_loop:
    cmpq %r11, %rcx
    jge .scale_done
    
    movq %r11, %rdx
    subq %rcx, %rdx        # rdx = remaining elements
    cmpq $4, %rdx
    jl .scale_scalar
    
    # AVX path: process 4 doubles
    vmovupd (%rbx,%rcx,8), %ymm2
    vmulpd %ymm5, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rcx,8)
    addq $4, %rcx
    jmp .scale_loop
    
.scale_scalar:
    movsd (%rbx,%rcx,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rbx,%rcx,8)
    incq %rcx
    jmp .scale_loop
    
.scale_done:
    # Step 2: For each k, add alpha * A[i][k] * B[k][:] to C[i][:]
    xorq %r9, %r9          # k = 0
.loop_k:
    cmpq %r12, %r9
    jge .next_i
    
    # Load A[i*nk + k]
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    movsd (%r14,%rax,8), %xmm2
    
    # Multiply by alpha
    mulsd %xmm0, %xmm2
    
    # Broadcast to ymm2
    vbroadcastsd %xmm2, %ymm2
    
    # Process columns: for j in 0..nj-1
    xorq %rcx, %rcx        # j = 0
.loop_j:
    cmpq %r11, %rcx
    jge .next_k
    
    movq %r11, %rdx
    subq %rcx, %rdx
    cmpq $4, %rdx
    jl .j_scalar
    
    # AVX path: process 4 doubles
    movq %r9, %rax
    imulq %r11, %rax
    addq %rcx, %rax
    
    vmovupd (%r15,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%rbx,%rcx,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%rcx,8)
    
    addq $4, %rcx
    jmp .loop_j
    
.j_scalar:
    # Scalar path: process 1 double
    movq %r9, %rax
    imulq %r11, %rax
    addq %rcx, %rax
    
    movsd (%r15,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%rbx,%rcx,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rbx,%rcx,8)
    
    incq %rcx
    jmp .loop_j
    
.next_k:
    incq %r9
    jmp .loop_k
    
.next_i:
    incq %r8
    jmp .loop_i
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
