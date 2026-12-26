```asm
.text
.globl trmm
.type trmm, @function

trmm:
    # System V calling convention:
    # rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save all arguments
    movq    %rdi, %r11        # r11 = m
    movq    %rsi, %r12        # r12 = n
    movq    %rdx, %r13        # r13 = A_base
    movq    %rcx, %r14        # r14 = B_base
    
    # Broadcast alpha to ymm0 (all 4 double lanes)
    # xmm0 has alpha in low 64 bits. We need [alpha, alpha, alpha, alpha] in ymm0.
    # Step 1: Get both doubles in xmm1 to be alpha using vpermilpd
    vmovapd %xmm0, %xmm1
    vpermilpd $0b0000, %xmm1, %xmm1   # xmm1 = [alpha, alpha]
    # Step 2: Broadcast xmm1 to ymm0
    vinsertf128 $0, %xmm1, %ymm0, %ymm0  # ymm0 low 128 = xmm1
    vinsertf128 $1, %xmm1, %ymm0, %ymm0  # ymm0 high 128 = xmm1
    
    # Compute n & ~3 for vector part length (in elements)
    movq    %r12, %r15
    andq    $-4, %r15         # r15 = n & ~3
    
    # i = 0
    xorl    %r9d, %r9d

.outer:
    cmpq    %r11, %r9
    jge     .done

    # Compute &B[i][0] = B_base + 8*i*n
    movq    %r12, %r8
    imulq   %r9, %r8
    salq    $3, %r8
    addq    %r14, %r8         # r8 = &B[i][0]
    
    # k loop: for k = i+1 to m-1
    movq    %r9, %r10
    incq    %r10              # k = i+1
    
    cmpq    %r11, %r10
    jge     .scale_row        # if k >= m, skip k loop
    
    # Initialize pointers for k = i+1
    # rax = &A[k][i] = A_base + 8*(k*m + i)
    movq    %r10, %rax
    imulq   %r11, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %r13, %rax        # rax = &A[k][i]
    
    # rbx = &B[k][0] = B_base + 8*k*n
    movq    %r10, %rbx
    imulq   %r12, %rbx
    salq    $3, %rbx
    addq    %r14, %rbx        # rbx = &B[k][0]
    
.k_loop:
    # Load A[k][i] and broadcast to ymm1
    vmovsd  (%rax), %xmm2
    vpermilpd $0b0000, %xmm2, %xmm2   # xmm2 = [a, a] where a = A[k][i]
    vinsertf128 $0, %xmm2, %ymm1, %ymm1  # ymm1 low 128 = xmm2
    vinsertf128 $1, %xmm2, %ymm1, %ymm1  # ymm1 high 128 = xmm2
    
    # Vector part: j = 0 to r15-1, step 4
    testq   %r15, %r15
    je      .scalar_part
    
    movq    $0, %rcx
.vec_loop:
    vmovupd (%rbx, %rcx, 8), %ymm2     # B[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2         # A[k][i] * B[k][j..j+3]
    vmovupd (%r8, %rcx, 8), %ymm3       # B[i][j..j+3]
    vaddpd  %ymm3, %ymm2, %ymm3
    vmovupd %ymm3, (%r8, %rcx, 8)
    addq    $4, %rcx
    cmpq    %r15, %rcx
    jl      .vec_loop

.scalar_part:
    cmpq    %r15, %r12
    je      .next_k
    
    movq    %r15, %rcx
.sc_loop:
    # Load A[k][i] and multiply with B[k][j], add to B[i][j]
    vmovsd  (%rax), %xmm2
    vmovsd  (%rbx, %rcx, 8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%r8, %rcx, 8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8, %rcx, 8)
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jl      .sc_loop

.next_k:
    # Advance to next k
    lea     (%rax, %r11, 8), %rax      # rax += 8*m
    lea     (%rbx, %r12, 8), %rbx      # rbx += 8*n
    incq    %r10
    cmpq    %r11, %r10
    jl      .k_loop

.scale_row:
    # Scale row i by alpha
    testq   %r15, %r15
    je      .sc_scale
    
    movq    $0, %rcx
.vec_scale:
    vmovupd (%r8, %rcx, 8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r8, %rcx, 8)
    addq    $4, %rcx
    cmpq    %r15, %rcx
    jl      .vec_scale

.sc_scale:
    cmpq    %r15, %r12
    je      .next_i
    
    movq    %r15, %rcx
.sc_scale_loop:
    vmovsd  (%r8, %rcx, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8, %rcx, 8)
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jl      .sc_scale_loop

.next_i:
    incq    %r9
    jmp     .outer

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size trmm, .-trmm
